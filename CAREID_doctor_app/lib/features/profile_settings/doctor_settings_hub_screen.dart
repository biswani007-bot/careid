import 'package:flutter/material.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';
import 'edit_doctor_profile_screen.dart';

/// Doctor Settings Hub Screen — Pixel-perfect reproduction of Figma node 10:3847
/// (CAREID-AIO-FIGMA)
///
/// Single source of truth for visual design: Figma node 10:3847
/// Single source of truth for business logic/data: CAREiD Doctor codebase
class DoctorSettingsHubScreen extends StatefulWidget {
  final String? doctorName;
  final String? subtitle;
  final String? regNumber;
  final String? hospitalName;
  final String? specialty;
  final String? yearsExperience;
  final String? consultationFee;
  final String? languages;
  final String? bio;
  final String? status;
  final String? patientsToday;
  final String? avgRating;

  const DoctorSettingsHubScreen({
    super.key,
    this.doctorName,
    this.subtitle,
    this.regNumber,
    this.hospitalName,
    this.specialty,
    this.yearsExperience,
    this.consultationFee,
    this.languages,
    this.bio,
    this.status,
    this.patientsToday,
    this.avgRating,
  });

  @override
  State<DoctorSettingsHubScreen> createState() =>
      _DoctorSettingsHubScreenState();
}

class _DoctorSettingsHubScreenState extends State<DoctorSettingsHubScreen> {
  DoctorProfile? _liveProfile;
  String? _liveName;
  String? _liveSpecialty;
  String? _liveReg;
  String? _livePhotoUrl;
  String? _liveHospital;
  String? _liveYearsExp;
  String? _liveConsultationFee;
  String? _rawFeeNumber;
  String? _feeCurrency;
  String? _standardServiceId;
  String? _liveLanguages;
  String? _liveBio;
  String? _liveStatus;
  String? _livePatientsToday;
  String? _liveAvgRating;
  List<Map<String, String>> _liveScheduleRows = const [];

  @override
  void initState() {
    super.initState();
    _loadLiveDoctorProfile();
  }

  Future<void> _loadLiveDoctorProfile() async {
    final session = SessionService();
    final cachedName = await session.getDoctorName();
    final cachedSpec = await session.getDoctorSpecialization();
    final cachedLic = await session.getDoctorLicense();
    if (mounted) {
      setState(() {
        if (cachedName.isNotEmpty) _liveName = cachedName;
        if (cachedSpec.isNotEmpty) _liveSpecialty = cachedSpec;
        if (cachedLic.isNotEmpty) _liveReg = 'REG: $cachedLic';
      });
    }

    try {
      final profile = await DoctorService().getMyProfile();
      if (!mounted) return;
      setState(() {
        _liveProfile = profile;
        if (profile.fullName.isNotEmpty) _liveName = profile.fullName;
        if (profile.primarySpecialization.isNotEmpty) {
          _liveSpecialty = profile.primarySpecialization;
        }
        if (profile.registrationNumber != null &&
            profile.registrationNumber!.isNotEmpty) {
          _liveReg = 'REG: ${profile.registrationNumber}';
        } else if (profile.licenseNumber != null &&
            profile.licenseNumber!.isNotEmpty) {
          _liveReg = 'REG: ${profile.licenseNumber}';
        }
        _livePhotoUrl = profile.profilePhotoUrl;
        _liveHospital = profile.primaryFacilityName;
        _liveYearsExp = profile.yearsOfExperience != null
            ? '${profile.yearsOfExperience} Years'
            : null;
        _liveLanguages = profile.languagesSpoken.isNotEmpty
            ? profile.languagesSpoken.join(', ')
            : null;
        final bioText =
            (profile.professionalSummary ?? profile.biography ?? '').trim();
        _liveBio = bioText.isNotEmpty ? bioText : null;
        _liveStatus =
            profile.verificationStatus.toUpperCase() == 'VERIFIED'
                ? 'Accepting Consultations'
                : 'Unavailable';
      });

      // Fetch live consultation services, appointments, ratings, and schedule in parallel
      final servicesFuture = DoctorService().getMyConsultationServices();
      final appointmentsFuture = AppointmentService().getMyAppointments(limit: 100);
      final ratingsFuture = DoctorService().getDoctorRatingsSummary(profile.id);
      final now = DateTime.now();
      final fromDate =
          '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final slotsFuture = AppointmentService().getMyScheduleSlots(fromDate: fromDate);

      final services = await servicesFuture;
      if (mounted && services.isNotEmpty) {
        final std = services.firstWhere(
          (s) => s['isActive'] == true,
          orElse: () => services.first,
        );
        final price = std['price']?.toString() ?? '';
        final currency = std['currency']?.toString() ?? 'USD';
        setState(() {
          _standardServiceId = std['id']?.toString();
          _rawFeeNumber = price;
          _feeCurrency = currency;
          _liveConsultationFee = price.isNotEmpty ? '$currency $price' : null;
        });
      }

      try {
        final appointments = await appointmentsFuture;
        int todayCount = 0;
        for (final apt in appointments) {
          final st = apt.status.toUpperCase();
          if (st == 'CANCELLED') continue;
          String aptDate = apt.appointmentDate.length >= 10
              ? apt.appointmentDate.substring(0, 10)
              : '';
          if (apt.startAtUtc != null && apt.startAtUtc!.isNotEmpty) {
            final local = DateTime.tryParse(apt.startAtUtc!)?.toLocal();
            if (local != null) {
              aptDate =
                  '${local.year.toString().padLeft(4, '0')}-${local.month.toString().padLeft(2, '0')}-${local.day.toString().padLeft(2, '0')}';
            }
          }
          if (aptDate == fromDate) todayCount++;
        }
        if (mounted) {
          setState(() => _livePatientsToday = todayCount.toString());
        }
      } catch (_) {}

      final ratings = await ratingsFuture;
      if (mounted && ratings != null) {
        final total = (ratings['totalRatings'] as num?)?.toInt() ?? 0;
        final avg = (ratings['averageRating'] as num?)?.toDouble();
        setState(() {
          _liveAvgRating =
              (total > 0 && avg != null) ? avg.toStringAsFixed(1) : null;
        });
      }

      try {
        final slotsResp = await slotsFuture;
        final rawSlots = (slotsResp['slots'] as List<dynamic>?) ??
            (slotsResp['data'] as List<dynamic>?) ??
            [];
        final rows = <Map<String, String>>[];
        final seenDays = <String>{};
        for (final item in rawSlots) {
          if (item is! Map) continue;
          final dateStr = item['date']?.toString() ??
              item['slotDate']?.toString() ??
              '';
          final start = item['startTime']?.toString() ?? '';
          final end = item['endTime']?.toString() ?? '';
          if (dateStr.isEmpty || start.isEmpty) continue;
          final parsed = DateTime.tryParse(dateStr);
          const weekdays = [
            'Monday',
            'Tuesday',
            'Wednesday',
            'Thursday',
            'Friday',
            'Saturday',
            'Sunday',
          ];
          final dayLabel = parsed != null
              ? weekdays[parsed.weekday - 1]
              : dateStr;
          if (seenDays.add(dayLabel)) {
            rows.add({
              'day': dayLabel,
              'time': end.isNotEmpty ? '$start - $end' : start,
            });
          }
          if (rows.length >= 7) break;
        }
        if (mounted) {
          setState(() => _liveScheduleRows = rows);
        }
      } catch (_) {}
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;

    // Dynamic values matching Figma node 10:3847 defaults
    final doctorName =
        _liveName ??
        widget.doctorName ??
        args?['doctorName'] as String? ??
        'Doctor Profile';
    final subtitle =
        _liveSpecialty ??
        widget.subtitle ??
        args?['subtitle'] as String? ??
        'Specialty not specified';
    final regNumber =
        _liveReg ??
        widget.regNumber ??
        args?['regNumber'] as String? ??
        'Reg No: —';
    final hospitalName =
        _liveHospital ??
        widget.hospitalName ??
        args?['hospitalName'] as String? ??
        'No primary hospital affiliated';
    final specialty =
        _liveSpecialty ??
        widget.specialty ??
        args?['specialty'] as String? ??
        'Not specified';
    final yearsExperience =
        _liveYearsExp ??
        widget.yearsExperience ??
        args?['yearsExperience'] as String? ??
        '—';
    final consultationFee =
        _liveConsultationFee ??
        widget.consultationFee ??
        args?['consultationFee'] as String? ??
        '—';
    final languages =
        _liveLanguages ??
        widget.languages ??
        args?['languages'] as String? ??
        '—';
    final bio =
        _liveBio ??
        widget.bio ??
        args?['bio'] as String? ??
        'No professional bio recorded yet.';
    final status =
        _liveStatus ??
        widget.status ??
        args?['status'] as String? ??
        'Unavailable';
    final patientsToday =
        _livePatientsToday ??
        widget.patientsToday ??
        args?['patientsToday'] as String? ??
        '—';
    final avgRating =
        _liveAvgRating ??
        widget.avgRating ??
        args?['avgRating'] as String?;

    return Scaffold(
      backgroundColor: const Color(0xFFFFF7ED),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.95, -0.3),
            end: Alignment(0.95, 0.3),
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 1. Mobile Header (Node 10:3877)
              _buildHeader(context),

              // 2. Scrollable Body (Node 10:3883)
              Expanded(
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: Column(
                    children: [
                      // Section 3.1: Profile Header Card (Node 10:3884)
                      _buildProfileHeaderCard(
                        context,
                        doctorName: doctorName,
                        subtitle: subtitle,
                        regNumber: regNumber,
                        hospitalName: hospitalName,
                      ),
                      const SizedBox(height: 24),

                      // Section 3.2: Professional Information Card (Node 10:3911)
                      _buildProfessionalInfoCard(
                        specialty: specialty,
                        yearsExperience: yearsExperience,
                        consultationFee: consultationFee,
                        languages: languages,
                        bio: bio,
                      ),
                      const SizedBox(height: 24),

                      // Section 3.3: Current Status Card (Node 10:3946)
                      _buildCurrentStatusCard(
                        status: status,
                        patientsToday: patientsToday,
                        avgRating: avgRating,
                      ),
                      const SizedBox(height: 24),

                      // Section 3.4: Availability Card (Node 10:3966)
                      _buildAvailabilityCard(),
                      const SizedBox(height: 24),

                      // Section 3.5: Settings Module Cards (Node 10:3985)
                      _buildSettingsModules(context),
                      const SizedBox(height: 24),

                      // Section 3.6: Sign Out Action Button (Node 10:4020)
                      _buildSignOutButton(context),

                      // Extra spacing for floating bottom navigation shell
                      const SizedBox(height: 100),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 3),
    );
  }

  // ==========================================
  // 1. Mobile Header (Figma Node 10:3877)
  // Height: 64px, Background: #F8F9FA, DropShadow: 0 1px 1px rgba(0,0,0,0.05)
  // Back button + Centered "Profile" title + 32px right spacer
  // ==========================================
  Widget _buildHeader(BuildContext context) {
    return Container(
      height: 64,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back Button (Node 10:3878)
          GestureDetector(
            onTap: () {
              if (Navigator.canPop(context)) {
                Navigator.pop(context);
              } else {
                Navigator.pushReplacementNamed(
                  context,
                  AppRoutes.doctorProfile,
                );
              }
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 48,
              alignment: Alignment.centerLeft,
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: Color(0xFF28006D),
              ),
            ),
          ),

          // Title: Profile (Node 10:3881)
          const Text(
            'Profile',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: Color(0xFF28006D),
              height: 1.4,
            ),
          ),

          // Right Spacer (Node 10:3882, 32px)
          const SizedBox(width: 32, height: 32),
        ],
      ),
    );
  }

  // ==========================================
  // Section 3.1: Profile Header Card (Figma Node 10:3884)
  // Avatar with verified badge, Doctor Name, Subtitle, Reg Badge, Hospital Badge, Edit Profile Button
  // ==========================================
  Widget _buildProfileHeaderCard(
    BuildContext context, {
    required String doctorName,
    required String subtitle,
    required String regNumber,
    required String hospitalName,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF3F4F5), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        children: [
          // Doctor Avatar with Verified Badge (Node 10:3885)
          SizedBox(
            width: 128,
            height: 128,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                // Circular Avatar with 4px #F8F9FA border
                Container(
                  width: 128,
                  height: 128,
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFF8F9FA),
                      width: 4,
                    ),
                  ),
                  child: ClipOval(
                    child: PatientAvatarHelper.buildAvatar(
                      name: doctorName,
                      photoUrl: _livePhotoUrl,
                      radius: 52,
                      backgroundColor: const Color(0xFFE8DDFF),
                      textColor: const Color(0xFF28006D),
                    ),
                  ),
                ),

                // Bottom-right Teal Badge (Node 10:3888)
                Positioned(
                  bottom: 4,
                  right: 4,
                  child: Container(
                    width: 32,
                    height: 32,
                    decoration: BoxDecoration(
                      color: const Color(0xFF006971),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFFF8F9FA),
                        width: 2,
                      ),
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.verified_rounded,
                        size: 16,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Doctor Name (Node 10:3894)
          Text(
            doctorName,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 28,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.25,
            ),
          ),
          const SizedBox(height: 6),

          // Subtitle: Senior Cardiologist • HV360 Verified (Node 10:3897)
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.normal,
              color: Color(0xFF494552),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),

          // Badges: Reg No & Hospital (Node 10:3899)
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 8,
            children: [
              // Reg No Badge (Node 10:3900)
              Container(
                height: 26,
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1E3E4),
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
                ),
                child: Text(
                  regNumber,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: Color(0xFF494552),
                    height: 1.33,
                  ),
                ),
              ),

              // Hospital Badge (Node 10:3902)
              Container(
                height: 26,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0x1A006971), // rgba(0,105,113,0.1)
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      Icons.apartment_rounded,
                      size: 14,
                      color: Color(0xFF006971),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      hospitalName,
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
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Edit Profile Button (Node 10:3906)
          GestureDetector(
            key: const Key('doctor_settings_edit_profile_button'),
            onTap: () async {
              final profile = _liveProfile ??
                  DoctorProfile(
                    id: await SessionService().getDoctorId() ?? '',
                    userId: await SessionService().getUserId() ?? '',
                    fullName: _liveName ?? 'Doctor',
                    primarySpecialization: _liveSpecialty ?? '',
                    verificationStatus: 'PENDING',
                  );
              if (!context.mounted) return;
              if (profile.id.isEmpty) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text('Unable to load profile for editing.'),
                  ),
                );
                return;
              }
              final updated = await Navigator.push<bool>(
                context,
                MaterialPageRoute(
                  builder: (_) => EditDoctorProfileScreen(
                    profile: profile,
                    initialConsultationFee: _rawFeeNumber,
                    initialCurrency: _feeCurrency,
                    standardServiceId: _standardServiceId,
                  ),
                ),
              );
              if (updated == true && mounted) {
                _loadLiveDoctorProfile();
              }
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 44,
              width: double.infinity,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9999),
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(Icons.edit_outlined, size: 18, color: Colors.white),
                  SizedBox(width: 8),
                  Text(
                    'Edit Profile',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.1,
                      color: Colors.white,
                      height: 1.42,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Section 3.2: Professional Information Card (Figma Node 10:3911)
  // Specialty, Experience, Consultation Fee, Languages, Bio
  // ==========================================
  Widget _buildProfessionalInfoCard({
    required String specialty,
    required String yearsExperience,
    required String consultationFee,
    required String languages,
    required String bio,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF3F4F5), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Icon + "Professional Information" (Node 10:3913)
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0x1A28006D), // rgba(40,0,109,0.1)
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Center(
                  child: Icon(
                    Icons.medical_services_outlined,
                    size: 20,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              const Expanded(
                child: Text(
                  'Professional Information',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF191C1D),
                    height: 1.4,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 24),

          // Field 1: Specialty (Node 10:3920)
          _buildInfoField(label: 'Specialty', value: specialty),
          const SizedBox(height: 16),

          // Field 2: Years of Experience (Node 10:3925)
          _buildInfoField(label: 'Years of Experience', value: yearsExperience),
          const SizedBox(height: 16),

          // Field 3: Consultation Fee (Standard) (Node 10:3930)
          _buildInfoField(
            label: 'Consultation Fee (Standard)',
            value: consultationFee,
          ),
          const SizedBox(height: 16),

          // Field 4: Languages Spoken (Node 10:3935)
          _buildInfoField(label: 'Languages Spoken', value: languages),
          const SizedBox(height: 16),

          // Field 5: Bio (Node 10:3940)
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Bio',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  letterSpacing: 0.5,
                  color: Color(0xFF7A7583),
                  height: 1.33,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F5),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  bio,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF191C1D),
                    height: 1.62,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildInfoField({required String label, required String value}) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 12,
            fontWeight: FontWeight.w500,
            letterSpacing: 0.5,
            color: Color(0xFF7A7583),
            height: 1.33,
          ),
        ),
        const SizedBox(height: 4),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F4F5),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Text(
            value,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.normal,
              color: Color(0xFF191C1D),
              height: 1.42,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // Section 3.3: Current Status Card (Figma Node 10:3946)
  // Deep Purple #28006D, Green status dot, 24 Patients Today, 4.9 Avg Rating
  // ==========================================
  Widget _buildCurrentStatusCard({
    required String status,
    required String patientsToday,
    String? avgRating,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFF28006D),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading: Current Status (Node 10:3950)
          const Text(
            'Current Status',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Colors.white,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),

          // Status Row: Green dot + Accepting Consultations (Node 10:3951)
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: const BoxDecoration(
                  color: Color(0xFF006971),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  status,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.1,
                    color: Colors.white,
                    height: 1.42,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Horizontal Divider (Node 10:3955)
          Container(
            height: 1,
            width: double.infinity,
            color: const Color(0x33E8DDFF), // rgba(232,221,255,0.2)
          ),
          const SizedBox(height: 20),

          // Two Stat Columns (Node 10:3956, 10:3961)
          Row(
            children: [
              // Stat 1: Patients Today
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      patientsToday,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 40,
                        fontWeight: FontWeight.bold,
                        letterSpacing: -0.8,
                        color: Colors.white,
                        height: 1.2,
                      ),
                    ),
                    const SizedBox(height: 2),
                    const Text(
                      'Patients Today',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: Color(0xCCE8DDFF),
                        height: 1.33,
                      ),
                    ),
                  ],
                ),
              ),

              // Stat 2: Avg Rating (shown only when real rating data exists)
              if (avgRating != null && avgRating.isNotEmpty)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        avgRating,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 40,
                          fontWeight: FontWeight.bold,
                          letterSpacing: -0.8,
                          color: Colors.white,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: 2),
                      const Text(
                        'Avg Rating',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          letterSpacing: 0.5,
                          color: Color(0xCCE8DDFF),
                          height: 1.33,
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
  // Section 3.4: Availability Card (Figma Node 10:3966)
  // Mon-Fri, Sat, Sun Availability schedule
  // ==========================================
  Widget _buildAvailabilityCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFF3F4F5), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Heading: Availability (Node 10:3968)
          const Text(
            'Availability',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 12),

          if (_liveScheduleRows.isEmpty)
            _buildAvailabilityRow(
              day: 'Schedule',
              time: 'No upcoming slots configured',
              hasDivider: false,
              isUnavailable: true,
            )
          else
            for (int i = 0; i < _liveScheduleRows.length; i++)
              _buildAvailabilityRow(
                day: _liveScheduleRows[i]['day'] ?? '',
                time: _liveScheduleRows[i]['time'] ?? '',
                hasDivider: i < _liveScheduleRows.length - 1,
                isUnavailable: false,
              ),
        ],
      ),
    );
  }

  Widget _buildAvailabilityRow({
    required String day,
    required String time,
    required bool hasDivider,
    required bool isUnavailable,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: hasDivider
            ? const Border(
                bottom: BorderSide(color: Color(0xFFE1E3E4), width: 1),
              )
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            day,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.normal,
              color: Color(0xFF494552),
              height: 1.42,
            ),
          ),
          Text(
            time,
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.1,
              color: isUnavailable
                  ? const Color(0xFF7A7583)
                  : const Color(0xFF191C1D),
              height: 1.42,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Section 3.5: Settings Module Cards (Figma Node 10:3985)
  // Account Settings, Security & Privacy, Help & Support
  // ==========================================
  Widget _buildSettingsModules(BuildContext context) {
    return Column(
      children: [
        // Module 0: Consultation Services & Pricing
        _buildModuleCard(
          context,
          icon: Icons.medical_services_outlined,
          title: 'Consultation Services',
          subtitle:
              'Configure consultation modes, durations, prices, currencies, and active status.',
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.consultationServices);
          },
        ),
        const SizedBox(height: 24),

        // Module 0.5: Schedule & Manual Slots
        _buildModuleCard(
          context,
          icon: Icons.calendar_month_outlined,
          title: 'Schedule & Manual Slots',
          subtitle:
              'Create, edit, and cancel manual appointment slots synced with Doctor Web.',
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.scheduleSlots);
          },
        ),
        const SizedBox(height: 24),

        // Module 1: Account Settings (Node 10:3986)
        _buildModuleCard(
          context,
          icon: Icons.manage_accounts_outlined,
          title: 'Account Settings',
          subtitle:
              'Manage your email, password, connected devices, and primary clinic details.',
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              const SnackBar(content: Text('Account Settings active')),
            );
          },
        ),
        const SizedBox(height: 24),

        // Module 2: Security & Privacy (Node 10:3997)
        _buildModuleCard(
          context,
          icon: Icons.shield_outlined,
          title: 'Security & Privacy',
          subtitle:
              'Configure 2FA, review audit logs, and manage patient data sharing permissions.',
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.securityPrivacy);
          },
        ),
        const SizedBox(height: 24),

        // Module 3: Help & Support (Node 10:4008)
        _buildModuleCard(
          context,
          icon: Icons.help_outline_rounded,
          title: 'Help & Support',
          subtitle:
              'Access the clinical knowledge base, contact technical support, or report an issue.',
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.supportInfo);
          },
        ),
      ],
    );
  }

  Widget _buildModuleCard(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(21),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFF3F4F5), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000), // rgba(0,0,0,0.05)
              offset: Offset(0, 2),
              blurRadius: 4,
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0x1A28006D), // rgba(40,0,109,0.1)
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Center(
                          child: Icon(
                            icon,
                            size: 20,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          title,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF191C1D),
                            height: 1.5,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward_ios_rounded,
                  size: 14,
                  color: Color(0xFF494552),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              subtitle,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.normal,
                color: Color(0xFF494552),
                height: 1.42,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // Section 3.6: Sign Out Action Button (Figma Node 10:4020, 10:4021)
  // Border: 1px solid #BA1A1A, Text & Icon #BA1A1A
  // ==========================================
  Widget _buildSignOutButton(BuildContext context) {
    return Center(
      child: OutlinedButton(
        onPressed: () {
          _showSignOutDialog(context);
        },
        style: OutlinedButton.styleFrom(
          side: const BorderSide(color: Color(0xFFBA1A1A), width: 1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 33, vertical: 13),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: const [
            Icon(Icons.logout_rounded, size: 16, color: Color(0xFFBA1A1A)),
            SizedBox(width: 8),
            Text(
              'Sign Out',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                letterSpacing: 0.1,
                color: Color(0xFFBA1A1A),
                height: 1.42,
              ),
            ),
          ],
        ),
      ),
    );
  }

  void _showSignOutDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: const Text('Sign Out'),
        content: const Text(
          'Are you sure you want to sign out of CareID Doctor?',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.pop(ctx);
              try {
                await AuthService().logout();
              } catch (_) {}
              if (!context.mounted) return;
              Navigator.pushNamedAndRemoveUntil(
                context,
                AppRoutes.login,
                (route) => false,
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              foregroundColor: Colors.white,
            ),
            child: const Text('Sign Out'),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Floating Bottom Navigation Shell (Figma Node 10:3848)
  // Width: 351px, Height: 80px, Rounded: 9999px
  // Tab 4 (Profile) is active with Cyan Highlight Pill (#76F1FF)
  // ==========================================
}
