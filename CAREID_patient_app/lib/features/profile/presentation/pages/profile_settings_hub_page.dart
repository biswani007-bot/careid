import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../auth/data/auth_service.dart';
import '../../../family/data/family_service.dart';
import '../../data/demo_patient_profile_store.dart';

/// Screen 78: Profile & Settings Hub
/// Node ID: 20:24204
class ProfileSettingsHubPage extends StatefulWidget {
  const ProfileSettingsHubPage({super.key});

  @override
  State<ProfileSettingsHubPage> createState() => _ProfileSettingsHubPageState();
}

class _ProfileSettingsHubPageState extends State<ProfileSettingsHubPage> {
  bool _biometricLoginEnabled = true;
  int? _familyCount;
  int? _activeSessionsCount;
  bool _isLoadingSessions = false;
  bool _sessionsUnavailable = false;
  String? _installedVersion;

  static const MethodChannel _appInfoChannel = MethodChannel('com.careid.patient/app_info');

  @override
  void initState() {
    super.initState();
    _loadAppVersion();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _loadLiveProfileHubData();
      }
    });
  }

  Future<void> _loadAppVersion() async {
    try {
      final version = await _appInfoChannel.invokeMethod<String>('getVersionName');
      if (!mounted) return;
      if (version != null && version.trim().isNotEmpty) {
        setState(() {
          _installedVersion = version.trim();
        });
      }
    } catch (_) {
      // Fallback handled in _versionDisplayLabel
    }
  }

  String _versionDisplayLabel() {
    final envLabel = ApiConstants.isUsingLocalBackend ? 'Local Integration' : 'Production';
    final ver = _installedVersion;
    if (ver == null || ver.isEmpty) {
      return 'Version unavailable ($envLabel)';
    }
    return 'v$ver ($envLabel)';
  }

  Future<void> _loadLiveProfileHubData() async {
    final store = DemoPatientProfileStore.instance;
    if (store.isTestMode) return;
    if (mounted) {
      setState(() {
        _isLoadingSessions = true;
        _sessionsUnavailable = false;
      });
    }
    await store.loadFromBackend();
    final famRes = await FamilyService.instance.getMembers();
    final sessRes = await AuthService.instance.getActiveSessions();
    if (!mounted) return;
    setState(() {
      if (famRes.isSuccess && famRes.data != null) {
        _familyCount = famRes.data!.length;
      }
      _isLoadingSessions = false;
      if (sessRes.isSuccess && sessRes.data != null) {
        _activeSessionsCount = sessRes.data!.length;
        _sessionsUnavailable = false;
      } else {
        _activeSessionsCount = null;
        _sessionsUnavailable = true;
      }
    });
  }

  String _sessionsSubtitle() {
    if (_isLoadingSessions && _activeSessionsCount == null) {
      return context.tr('checking_sessions');
    }
    if (_sessionsUnavailable || _activeSessionsCount == null) {
      return context.tr('session_unavailable');
    }
    if (_activeSessionsCount == 0) {
      return context.tr('no_active_sessions');
    }
    if (_activeSessionsCount == 1) {
      return context.isSpanish ? '1 sesión activa' : '1 active session';
    }
    return context.isSpanish
        ? '$_activeSessionsCount sesiones activas'
        : '$_activeSessionsCount active sessions';
  }

  void _showLogoutDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          context.tr('logout_title'),
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.bold,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          context.tr('logout_confirm'),
          style: GoogleFonts.plusJakartaSans(color: const Color(0xFF494552)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              context.tr('cancel'),
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () async {
              Navigator.of(ctx).pop();
              await SessionManager.instance.clearSession();
            },
            child: Text(
              context.tr('logout'),
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _showDeleteAccountDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Delete Account',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.bold,
            color: const Color(0xFFBA1A1A),
          ),
        ),
        content: Text(
          'This will irreversibly erase all your medical records and digital health cards. Are you sure you want to proceed?',
          style: GoogleFonts.plusJakartaSans(color: const Color(0xFF494552)),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
              ),
            ),
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Account deletion request submitted.',
                    style: GoogleFonts.plusJakartaSans(),
                  ),
                  backgroundColor: const Color(0xFFBA1A1A),
                ),
              );
            },
            child: Text(
              'Delete Forever',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.bold,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFF8F9FF), Color(0xFFFFFFFF)],
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: ListView(
              padding: EdgeInsets.only(
                top: 72,
                left: 16,
                right: 16,
                bottom: 132 + MediaQuery.paddingOf(context).bottom,
              ),
              children: [
                _buildProfileHeaderCard(),
                const SizedBox(height: 24),
                _buildQuickHealthSummaryRow(),
                const SizedBox(height: 24),
                _buildAccountSettingsGroup(),
                const SizedBox(height: 24),
                _buildMedicalInformationGroup(),
                const SizedBox(height: 24),
                _buildSecurityGroup(),
                const SizedBox(height: 24),
                _buildPrivacyGroup(),
                const SizedBox(height: 24),
                _buildApplicationGroup(),
                const SizedBox(height: 24),
                _buildAccountActionsGroup(),
                const SizedBox(height: 24),
              ],
            ),
          ),
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(context),
          ),
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: CareIDBottomNavBar(currentIndex: 3),
          ),
        ],
      ),
    );
  }

  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 1,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: SafeArea(
        bottom: false,
        child: Container(
          constraints: const BoxConstraints(minHeight: 64),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Back Button
              InkWell(
                onTap: () {
                  if (Navigator.of(context).canPop()) {
                    Navigator.of(context).pop();
                  } else {
                    Navigator.of(context).pushReplacementNamed(AppRoutes.home);
                  }
                },
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  width: 44,
                  height: 44,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFCBC4D4).withValues(alpha: 0.3),
                    ),
                  ),
                  child: const Icon(
                    Icons.arrow_back_ios_new,
                    size: 16,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),

              const SizedBox(width: 8),

              // Title
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Text(
                        context.tr('profile'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/images/card_id_badge.png',
                      height: 20,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 6),

              // Language Toggle Pill
              Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFF1F3FE),
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(color: const Color(0xFFC0C6D6)),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000),
                      blurRadius: 1,
                      offset: Offset(0, 1),
                    ),
                  ],
                ),
                padding: const EdgeInsets.all(3),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    _buildLanguageButton('EN'),
                    _buildLanguageButton('ESP'),
                  ],
                ),
              ),

              const SizedBox(width: 6),

              const CareIDNotificationButton(),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildLanguageButton(String lang) {
    final bool isSelected = AppLocaleManager.instance.currentLanguage == lang;
    return GestureDetector(
      onTap: () => AppLocaleManager.instance.setLanguage(lang),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF5B14B8) : Colors.transparent,
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Text(
          lang,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF414754),
            letterSpacing: 0.4,
          ),
        ),
      ),
    );
  }

  Widget _buildProfileHeaderCard() {
    return AnimatedBuilder(
      animation: DemoPatientProfileStore.instance,
      builder: (context, _) {
        final profile = DemoPatientProfileStore.instance.currentProfile;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFCBC4D4).withOpacity(0.3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 1,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            children: [
              // Avatar with ring and verified badge
              Stack(
                clipBehavior: Clip.none,
                alignment: Alignment.bottomRight,
                children: [
                  Container(
                    width: 128,
                    height: 128,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF75F2FE),
                        width: 4,
                      ),
                    ),
                    child: ClipOval(
                      child: CareIDAvatarImage(
                        avatarUrl: profile.avatarAsset,
                        width: 104,
                        height: 104,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),

                  // Verified Badge
                  if (profile.isVerified)
                    Positioned(
                      bottom: 4,
                      right: 4,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFF006971),
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.1),
                              blurRadius: 4,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.verified,
                              size: 13,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'VERIFIED',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),

              const SizedBox(height: 16),

              // Name
              Text(
                profile.fullName.trim().isNotEmpty
                    ? profile.fullName
                    : 'Not provided',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: MediaQuery.sizeOf(context).width < 360 ? 24 : 28,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF0B1C30),
                ),
              ),

              const SizedBox(height: 6),

              // Member Meta Row
              Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.center,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      profile.patientId.isNotEmpty
                          ? profile.patientId
                          : 'CareID',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                        letterSpacing: 0.25,
                      ),
                    ),
                  ),
                  Text(
                    DemoPatientProfileStore.instance.memberSince.isNotEmpty
                        ? 'Member Since ${DemoPatientProfileStore.instance.memberSince}'
                        : (DemoPatientProfileStore.instance.isTestMode
                              ? 'Member Since Jan 2024'
                              : 'Verified Member'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Edit Profile Button
              InkWell(
                onTap: () {
                  Navigator.of(context)
                      .pushNamed(AppRoutes.profilePersonalDetails);
                },
                borderRadius: BorderRadius.circular(9999),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF28006D),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.edit_outlined,
                        size: 15,
                        color: Colors.white,
                      ),
                      const SizedBox(width: 8),
                      Text(
                        'Edit Profile',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                          letterSpacing: 0.28,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildQuickHealthSummaryRow() {
    return AnimatedBuilder(
      animation: DemoPatientProfileStore.instance,
      builder: (context, _) {
        final store = DemoPatientProfileStore.instance;
        final isTest = store.isTestMode;
        final cardVal = store.healthCardStatus.isNotEmpty
            ? '${store.healthCardStatus[0].toUpperCase()}${store.healthCardStatus.substring(1).toLowerCase()}'
            : (isTest ? 'Active' : 'Active');
        final insVal = store.insuranceStatus.isNotEmpty
            ? '${store.insuranceStatus[0].toUpperCase()}${store.insuranceStatus.substring(1).toLowerCase()}'
            : (store.isInsuranceActive
                  ? 'Not verified'
                  : (isTest ? 'Verified' : 'None'));
        final recVal = isTest ? '142' : '${store.totalRecordsCount}';
        final famVal = isTest ? '4' : '${_familyCount ?? 0}';
        final items = [
          _SummaryCardData(
            icon: Icons.credit_card_outlined,
            label: 'Card',
            value: cardVal,
            bgColor: const Color(0xFF75F2FE).withOpacity(0.2),
            borderColor: const Color(0xFF75F2FE).withOpacity(0.4),
            iconColor: const Color(0xFF006D76),
            labelColor: const Color(0xFF006D76),
            valueColor: const Color(0xFF006D76),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
          ),
          _SummaryCardData(
            icon: Icons.health_and_safety_outlined,
            label: 'Insurance',
            value: insVal,
            bgColor: const Color(0xFFD3E4FE).withOpacity(0.5),
            borderColor: const Color(0xFFCBC4D4),
            iconColor: const Color(0xFF28006D),
            labelColor: const Color(0xFF494552),
            valueColor: const Color(0xFF0B1C30),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.insuranceCardDetails),
          ),
          _SummaryCardData(
            icon: Icons.folder_shared_outlined,
            label: 'Records',
            value: recVal,
            bgColor: const Color(0xFFD3E4FE).withOpacity(0.5),
            borderColor: const Color(0xFFCBC4D4),
            iconColor: const Color(0xFF28006D),
            labelColor: const Color(0xFF494552),
            valueColor: const Color(0xFF0B1C30),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.healthRecordsLanding),
          ),
          _SummaryCardData(
            icon: Icons.people_outline_rounded,
            label: 'Family',
            value: famVal,
            bgColor: const Color(0xFFD3E4FE).withOpacity(0.5),
            borderColor: const Color(0xFFCBC4D4),
            iconColor: const Color(0xFF28006D),
            labelColor: const Color(0xFF494552),
            valueColor: const Color(0xFF0B1C30),
            onTap: () =>
                Navigator.of(context).pushNamed(AppRoutes.familyDashboard),
          ),
          _SummaryCardData(
            icon: Icons.qr_code_2_rounded,
            label: 'QR',
            value: 'Secure',
            bgColor: const Color(0xFFD3E4FE).withOpacity(0.5),
            borderColor: const Color(0xFFCBC4D4),
            iconColor: const Color(0xFF28006D),
            labelColor: const Color(0xFF494552),
            valueColor: const Color(0xFF0B1C30),
            onTap: () => Navigator.of(context).pushNamed(AppRoutes.qrDashboard),
          ),
        ];

        return SizedBox(
          height: 110,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            clipBehavior: Clip.none,
            itemCount: items.length,
            separatorBuilder: (_, __) => const SizedBox(width: 12),
            itemBuilder: (context, index) {
              final item = items[index];
              return InkWell(
                onTap: item.onTap,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 140,
                  padding: const EdgeInsets.symmetric(
                    vertical: 8,
                    horizontal: 12,
                  ),
                  decoration: BoxDecoration(
                    color: item.bgColor,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(color: item.borderColor),
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(item.icon, size: 20, color: item.iconColor),
                      const SizedBox(height: 4),
                      Text(
                        item.label,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: item.labelColor,
                        ),
                      ),
                      Text(
                        item.value,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: item.valueColor,
                          letterSpacing: 0.28,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildAccountSettingsGroup() {
    return _SettingsGroupContainer(
      title: 'Account Settings',
      children: [
        _SettingsRowItem(
          icon: Icons.person_outline_rounded,
          title: 'Personal Information',
          subtitle: 'Name, Address, Date of Birth',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.profilePersonalDetails);
          },
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.mail_outline_rounded,
          title: 'Email & Phone',
          subtitle: 'Manage your contact details',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.profilePersonalDetails);
          },
        ),
      ],
    );
  }

  Widget _buildMedicalInformationGroup() {
    final store = DemoPatientProfileStore.instance;
    final insSubtitle = store.insurancePolicyNumber.isNotEmpty
        ? '${store.insurancePolicyNumber} • ${store.insuranceProvider}'
        : (store.isTestMode
              ? 'Policy 44829 - Primary Health'
              : 'View active policy & coverage');
    return _SettingsGroupContainer(
      title: context.tr('medical_information'),
      children: [
        _SettingsRowItem(
          icon: Icons.health_and_safety_outlined,
          title: context.isSpanish ? 'Perfiles de salud' : 'Health Profiles',
          subtitle: context.isSpanish
              ? 'Condiciones, Alergias, Medicamentos'
              : 'Conditions, Allergies, Medications',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.profileMedicalSummary);
          },
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.credit_card_outlined,
          title: context.tr('insurance_details'),
          subtitle: insSubtitle,
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.insuranceCardDetails);
          },
        ),
      ],
    );
  }

  Widget _buildSecurityGroup() {
    return _SettingsGroupContainer(
      title: context.isSpanish ? 'Seguridad' : 'Security',
      children: [
        // Biometric Login Switch Row
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              const Icon(
                Icons.fingerprint_rounded,
                size: 22,
                color: Color(0xFF28006D),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('biometric_login'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    Text(
                      context.isSpanish
                          ? 'Usar biometría del dispositivo'
                          : (Theme.of(context).platform == TargetPlatform.iOS
                              ? 'Use Face ID or Touch ID'
                              : 'Use device biometrics'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
              Transform.scale(
                scale: 0.85,
                child: Switch(
                  value: _biometricLoginEnabled,
                  activeColor: Colors.white,
                  activeTrackColor: const Color(0xFF28006D),
                  inactiveThumbColor: Colors.white,
                  inactiveTrackColor: const Color(0xFFCBC4D4),
                  onChanged: (val) {
                    setState(() {
                      _biometricLoginEnabled = val;
                    });
                  },
                ),
              ),
            ],
          ),
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.pin_outlined,
          title: 'Change PIN',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.profileSecurityPrivacy);
          },
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.devices_outlined,
          title: context.tr('active_sessions'),
          subtitle: _sessionsSubtitle(),
          onTap: () async {
            await Navigator.of(context).pushNamed(AppRoutes.profileSecurityPrivacy);
            if (mounted) _loadLiveProfileHubData();
          },
        ),
      ],
    );
  }

  Widget _buildPrivacyGroup() {
    return _SettingsGroupContainer(
      title: context.isSpanish ? 'Privacidad' : 'Privacy',
      children: [
        _SettingsRowItem(
          icon: Icons.shield_outlined,
          title: context.tr('consent_management'),
          subtitle: context.isSpanish
              ? 'Quién puede ver tus datos'
              : 'Who can view your data',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.manageSharedAccess);
          },
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.share_outlined,
          title: context.isSpanish ? 'Compartir datos' : 'Data Sharing',
          subtitle: context.isSpanish
              ? 'Conexiones externas'
              : 'External app connections',
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.profileSecurityPrivacy);
          },
        ),
      ],
    );
  }

  Widget _buildApplicationGroup() {
    return _SettingsGroupContainer(
      title: context.isSpanish ? 'Aplicación' : 'Application',
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
          child: Row(
            children: [
              const Icon(
                Icons.info_outline_rounded,
                size: 20,
                color: Color(0xFF28006D),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      context.tr('version'),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    Text(
                      _versionDisplayLabel(),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.description_outlined,
          title: context.tr('terms_privacy'),
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.termsPrivacyPolicy);
          },
        ),
        const _DividerLine(),
        _SettingsRowItem(
          icon: Icons.headset_mic_outlined,
          title: context.tr('support_center'),
          subtitle: context.tr('support_subtitle'),
          onTap: () {
            Navigator.of(context).pushNamed(AppRoutes.supportCenter);
          },
        ),
      ],
    );
  }

  Widget _buildAccountActionsGroup() {
    return _SettingsGroupContainer(
      title: context.tr('account_actions'),
      children: [
        InkWell(
          onTap: _showLogoutDialog,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                const Icon(
                  Icons.logout_rounded,
                  size: 20,
                  color: Color(0xFFBA1A1A),
                ),
                const SizedBox(width: 16),
                Text(
                  context.tr('logout'),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFBA1A1A),
                  ),
                ),
              ],
            ),
          ),
        ),
        const _DividerLine(),
        InkWell(
          onTap: _showDeleteAccountDialog,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            child: Row(
              children: [
                const Icon(
                  Icons.delete_outline_rounded,
                  size: 20,
                  color: Color(0xFFBA1A1A),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Delete Account',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFFBA1A1A),
                        ),
                      ),
                      Text(
                        'Irreversibly erase all medical data',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          color: const Color(0xFFBA1A1A).withOpacity(0.7),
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
    );
  }
}

class _SummaryCardData {
  final IconData icon;
  final String label;
  final String value;
  final Color bgColor;
  final Color borderColor;
  final Color iconColor;
  final Color labelColor;
  final Color valueColor;
  final VoidCallback onTap;

  _SummaryCardData({
    required this.icon,
    required this.label,
    required this.value,
    required this.bgColor,
    required this.borderColor,
    required this.iconColor,
    required this.labelColor,
    required this.valueColor,
    required this.onTap,
  });
}

class _SettingsGroupContainer extends StatelessWidget {
  final String title;
  final List<Widget> children;

  const _SettingsGroupContainer({required this.title, required this.children});

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 8),
          child: Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF494552),
              letterSpacing: 0.28,
            ),
          ),
        ),
        Container(
          width: double.infinity,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFCBC4D4).withOpacity(0.3)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.04),
                blurRadius: 4,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(children: children),
        ),
      ],
    );
  }
}

class _SettingsRowItem extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final VoidCallback onTap;

  const _SettingsRowItem({
    required this.icon,
    required this.title,
    this.subtitle,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        child: Row(
          children: [
            Icon(icon, size: 20, color: const Color(0xFF28006D)),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  if (subtitle != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      subtitle!,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 20,
              color: Color(0xFF494552),
            ),
          ],
        ),
      ),
    );
  }
}

class _DividerLine extends StatelessWidget {
  const _DividerLine();

  @override
  Widget build(BuildContext context) {
    return Divider(
      height: 1,
      thickness: 1,
      indent: 20,
      endIndent: 20,
      color: const Color(0xFFCBC4D4).withOpacity(0.3),
    );
  }
}
