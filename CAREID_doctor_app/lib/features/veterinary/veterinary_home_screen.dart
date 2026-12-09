import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';

class VeterinaryHomeScreen extends StatefulWidget {
  const VeterinaryHomeScreen({super.key});

  @override
  State<VeterinaryHomeScreen> createState() => _VeterinaryHomeScreenState();
}

class _VeterinaryHomeScreenState extends State<VeterinaryHomeScreen> {
  final SessionService _session = SessionService();
  final DoctorService _doctorService = DoctorService();
  final AuthService _authService = AuthService();

  bool _isLoading = true;
  DoctorProfile? _profile;
  String _cachedName = '';
  String _cachedSpecialization = '';
  String _cachedFacility = '';
  String _cachedLicense = '';
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _loadVeterinaryProfile();
  }

  Future<void> _loadVeterinaryProfile() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    final results = await Future.wait([
      _session.getDoctorName(),
      _session.getDoctorSpecialization(),
      _session.getDoctorFacility(),
      _session.getDoctorLicense(),
    ]);

    if (mounted) {
      setState(() {
        _cachedName = results[0];
        _cachedSpecialization = results[1];
        _cachedFacility = results[2];
        _cachedLicense = results[3];
      });
    }

    try {
      final profile = await _doctorService.getMyProfile();
      if (mounted) {
        setState(() {
          _profile = profile;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorMessage = 'Could not refresh veterinary profile from server.';
          _isLoading = false;
        });
      }
    }
  }

  Future<void> _handleLogout() async {
    try {
      await _authService.logout();
    } catch (_) {
      await _session.clearSession();
    }
    if (!mounted) return;
    Navigator.pushNamedAndRemoveUntil(
      context,
      AppRoutes.login,
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    final fullName = _profile?.fullName.isNotEmpty == true
        ? _profile!.fullName
        : (_cachedName.isNotEmpty ? _cachedName : 'Veterinarian');
    final displayName =
        fullName.startsWith('Dr.') ? fullName : 'Dr. $fullName';
    final specialization = _profile?.primarySpecialization.isNotEmpty == true
        ? _profile!.primarySpecialization
        : (_cachedSpecialization.isNotEmpty
            ? _cachedSpecialization
            : 'Veterinary Medicine');
    final licenseNumber = _profile?.registrationNumber?.isNotEmpty == true
        ? _profile!.registrationNumber!
        : (_profile?.licenseNumber?.isNotEmpty == true
            ? _profile!.licenseNumber!
            : (_cachedLicense.isNotEmpty ? _cachedLicense : 'Not on file'));
    final clinicName = _cachedFacility.isNotEmpty
        ? _cachedFacility
        : (_profile?.department?.isNotEmpty == true
            ? _profile!.department!
            : 'Assigned Veterinary Clinic');
    final verificationStatus =
        (_profile?.verificationStatus ?? 'PENDING').toUpperCase();
    final isVerified = verificationStatus == 'VERIFIED';

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        automaticallyImplyLeading: false,
        title: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: const Color(0xFF006971).withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(10),
              ),
              child: const Icon(
                Icons.pets_rounded,
                color: Color(0xFF006971),
                size: 20,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'CareID Veterinary',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF191C1D),
                    ),
                  ),
                  Text(
                    'Isolated Animal Care Workspace',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            onPressed: _isLoading ? null : _loadVeterinaryProfile,
            icon: const Icon(Icons.refresh_rounded, color: Color(0xFF494552)),
          ),
          IconButton(
            tooltip: 'Sign Out',
            onPressed: _handleLogout,
            icon: const Icon(Icons.logout_rounded, color: Color(0xFFB3261E)),
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadVeterinaryProfile,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            if (_errorMessage != null) ...[
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF8E1),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFFFE082)),
                ),
                child: Row(
                  children: [
                    const Icon(Icons.info_outline,
                        color: Color(0xFF8D6E00), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _errorMessage!,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF5D4037),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
            ],

            // Identity & License Card
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF006971), Color(0xFF3F1D8B)],
                ),
                borderRadius: BorderRadius.circular(20),
                boxShadow: [
                  BoxShadow(
                    color: const Color(0xFF3F1D8B).withValues(alpha: 0.18),
                    blurRadius: 16,
                    offset: const Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 26,
                        backgroundColor: Colors.white.withValues(alpha: 0.18),
                        child: const Icon(
                          Icons.medical_services_rounded,
                          color: Colors.white,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              specialization,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: Colors.white.withValues(alpha: 0.88),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _StatusChip(
                        icon: isVerified
                            ? Icons.verified_rounded
                            : Icons.hourglass_top_rounded,
                        label: isVerified
                            ? 'License Verified'
                            : 'License $verificationStatus',
                        backgroundColor: isVerified
                            ? const Color(0xFF10B981).withValues(alpha: 0.24)
                            : const Color(0xFFF59E0B).withValues(alpha: 0.26),
                      ),
                      _StatusChip(
                        icon: Icons.badge_rounded,
                        label: 'Reg: $licenseNumber',
                        backgroundColor: Colors.white.withValues(alpha: 0.16),
                      ),
                    ],
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            if (!isVerified && !_isLoading) ...[
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: const Color(0xFFFDBA74)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Icon(Icons.warning_amber_rounded,
                        color: Color(0xFFC2410C), size: 20),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Your veterinary license is $verificationStatus. Pet clinical tools remain restricted until verified by a CareID administrator.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          color: const Color(0xFF7C2D12),
                          height: 1.4,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
            ],

            // Assigned Clinic Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE1E3E4)),
              ),
              child: Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.local_hospital_rounded,
                      color: Color(0xFF5B14B8),
                      size: 22,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Assigned Veterinary Clinic',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF79747E),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          clinicName,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF191C1D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 20),

            Text(
              'Veterinary Modules',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF191C1D),
              ),
            ),
            const SizedBox(height: 10),

            _DisabledModuleTile(
              icon: Icons.pets_rounded,
              title: 'Pet Patients',
              subtitle:
                  'Pet patient registry is available in Doctor Web and will be enabled on mobile soon.',
            ),
            const SizedBox(height: 10),
            _DisabledModuleTile(
              icon: Icons.calendar_month_rounded,
              title: 'Pet Appointments',
              subtitle:
                  'No scheduled pet appointments. Mobile veterinary scheduling is coming soon.',
            ),

            const SizedBox(height: 20),

            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Row(
                children: [
                  const Icon(Icons.lock_outline_rounded,
                      size: 18, color: Color(0xFF475569)),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Human patient records, human prescriptions, and human clinical modules are isolated and disabled for veterinary accounts.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        color: const Color(0xFF475569),
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 24),

            OutlinedButton.icon(
              onPressed: _handleLogout,
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFFB3261E),
                side: const BorderSide(color: Color(0xFFFCA5A5)),
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.logout_rounded, size: 18),
              label: Text(
                'Sign Out of Veterinary Workspace',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;

  const _StatusChip({
    required this.icon,
    required this.label,
    required this.backgroundColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 6),
          Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
        ],
      ),
    );
  }
}

class _DisabledModuleTile extends StatelessWidget {
  final IconData icon;
  final String title;
  final String subtitle;

  const _DisabledModuleTile({
    required this.icon,
    required this.title,
    required this.subtitle,
  });

  @override
  Widget build(BuildContext context) {
    return Opacity(
      opacity: 0.72,
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE1E3E4)),
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: const Color(0xFFF1F5F9),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(icon, color: const Color(0xFF64748B), size: 22),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF191C1D),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 2),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          'Coming Soon',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    subtitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF494552),
                      height: 1.35,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
