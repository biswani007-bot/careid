import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';

import 'package:care_id_patient_app/features/home/data/health_card_service.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/appointments/data/appointments_repository.dart';
import 'package:care_id_patient_app/features/appointments/domain/models/appointment_models.dart';
import 'package:care_id_patient_app/features/qr/data/qr_service.dart';

import '../../../../core/session/session_manager.dart';
import '../../../../core/state/app_data_sync_manager.dart';

/// Page 13: Home - Option 6 (Figma node 20:19552)
///
/// Central hub of the CareID Patient Experience featuring:
/// - Frosted Top App Bar with patient avatar, status badge, CareID logo, notification bell
/// - Glassmorphic Hero Health Card with dual diffuse ambient glows (via radial gradient shader),
///   watermark pattern, patient details, ICE Active emergency badge, DOB/Blood Group,
///   authentic QR code, and "Add to Wallet" action
/// - Provider invitation notice with dedicated vertical clearance
/// - 2x2 Bento grid for Health Records with soft visible drop shadows
/// - 2x2 Bento grid for Quick Actions with identical drop shadows and badges
/// - Upcoming appointments card (Dental Appointment & Prescription Collection)
/// - Symmetrically aligned Bottom Navigation Bar with centered QR FAB, bright cyan
///   active pill, and uniform 20x20 icons
class HomePage extends StatefulWidget {
  const HomePage({super.key});

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  List<PatientAppointment> _liveUpcomingAppointments = [];

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _initLiveSync();
      }
    });
    AppDataSyncManager.instance.appointmentsTick.addListener(
      _onAppointmentsTick,
    );
    AppDataSyncManager.instance.profileTick.addListener(_onProfileTick);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed &&
        mounted &&
        SessionManager.instance.isAuthenticated &&
        !DemoPatientProfileStore.instance.isTestMode) {
      _loadLiveAppointments();
    }
  }

  void _onAppointmentsTick() {
    if (!mounted) return;
    final upcoming = AppointmentsRepository.instance.getAppointments(
      status: AppointmentStatus.upcoming,
    );
    setState(() {
      _liveUpcomingAppointments = upcoming;
    });
  }

  void _onProfileTick() {
    if (mounted) {
      setState(() {});
    }
  }

  void _initLiveSync() async {
    if (DemoPatientProfileStore.instance.isTestMode) return;
    if (!SessionManager.instance.isAuthenticated) {
      if (mounted) {
        setState(() => _liveUpcomingAppointments = []);
      }
      return;
    }
    _loadLiveAppointments();
    await Future.wait([
      if (DemoPatientProfileStore.instance.fullName.isEmpty)
        DemoPatientProfileStore.instance.loadFromBackend(),
      HealthCardService.instance.getHealthCards(),
      QrService.instance.getMyQr(),
    ]);
  }

  void _loadLiveAppointments() async {
    try {
      await AppointmentsRepository.instance.syncWithBackend();
      final upcoming = AppointmentsRepository.instance.getAppointments(
        status: AppointmentStatus.upcoming,
      );
      if (mounted) {
        setState(() {
          _liveUpcomingAppointments = upcoming;
        });
      }
    } catch (_) {}
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppDataSyncManager.instance.appointmentsTick.removeListener(
      _onAppointmentsTick,
    );
    AppDataSyncManager.instance.profileTick.removeListener(_onProfileTick);
    super.dispose();
  }

  void _onCategoryTapped(String categoryName) {
    if (categoryName == 'Medical') {
      Navigator.of(context).pushNamed(AppRoutes.medicalRecords);
      return;
    }
    if (categoryName == 'Dental') {
      Navigator.of(context).pushNamed(AppRoutes.dentalRecords);
      return;
    }
    if (categoryName == 'Vision') {
      Navigator.of(context).pushNamed(AppRoutes.visionRecords);
      return;
    }
    if (categoryName == 'Pets') {
      Navigator.of(context).pushNamed(AppRoutes.petRecords);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$categoryName records opening...',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: const Color(0xFF3F1D8B),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  void _onQuickActionTapped(String actionName) {
    if (actionName == 'Insurance Card') {
      Navigator.of(context).pushNamed(AppRoutes.insuranceDashboard);
      return;
    }
    if (actionName == 'Add Family Member') {
      Navigator.of(context).pushNamed(
        AppRoutes.addFamilyMemberForm,
        arguments: const {'originTabIndex': 0},
      );
      return;
    }
    if (actionName == 'Book Appointment') {
      Navigator.of(context).pushNamed(AppRoutes.doctors);
      return;
    }
    if (actionName == 'Emergency') {
      Navigator.of(context).pushNamed(AppRoutes.emergencyCenter);
      return;
    }
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          '$actionName selected',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w500,
          ),
        ),
        backgroundColor: const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 1),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // 1. Fixed Top App Bar above Scrollable Main Content (prevents heading clipping)
          Column(
            children: [
              _buildTopAppBar(),
              Expanded(
                child: SingleChildScrollView(
                  physics: const BouncingScrollPhysics(),
                  padding: EdgeInsets.only(
                    top: 8,
                    bottom: 132 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      const SizedBox(height: 12),

                      // Hero Digital Health Card
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildHeroHealthCard(),
                      ),

                      // Dedicated vertical clearance so the card shadow does not interfere with the text
                      const SizedBox(height: 34),

                      // Provider Invitation Notice
                      _buildProviderInvitation(),

                      const SizedBox(height: 24),

                      // Health Records Section (2x2 Grid)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildHealthRecordsSection(),
                      ),

                      const SizedBox(height: 28),

                      // Quick Actions Section (2x2 Grid with identical drop shadows)
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildQuickActionsSection(),
                      ),

                      const SizedBox(height: 28),

                      // Upcoming Appointments Card
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        child: _buildUpcomingSection(),
                      ),

                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // 2. Fixed Unified Bottom Navigation Bar with Central Floating QR Action
          const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: CareIDBottomNavBar(currentIndex: 0),
          ),
        ],
      ),
    );
  }

  /// Top App Bar (Frosted Glass, Center Logo, Notification Bell and Avatar on right)
  Widget _buildTopAppBar() {
    final topPadding = MediaQuery.of(context).padding.top;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 10, sigmaY: 10),
        child: Container(
          height: 64 + topPadding,
          padding: EdgeInsets.only(top: topPadding),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.85),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.8),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A3F1D8B),
                blurRadius: 24,
                offset: Offset(0, 8),
              ),
            ],
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Dead Center Logo
              Center(
                child: Image.asset(
                  'assets/images/careid_fingerprint_logo.png',
                  key: const Key('home_header_careid_logo'),
                  height: 42,
                  fit: BoxFit.contain,
                  filterQuality: FilterQuality.medium,
                ),
              ),

              // Right End: Notification Bell + Avatar
              Positioned(
                right: 16,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Notification Bell Button with Red Unread Dot
                    const CareIDNotificationButton(),

                    const SizedBox(width: 8),

                    // User Avatar with Online Badge (navigates to Profile Hub)
                    InkWell(
                      onTap: () {
                        Navigator.of(context)
                            .pushNamed(AppRoutes.profileSettingsHub);
                      },
                      borderRadius: BorderRadius.circular(9999),
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: 40,
                            height: 40,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: const Color(0xFF3F1D8B),
                                width: 2,
                              ),
                            ),
                            child: ClipOval(
                              child: ListenableBuilder(
                                listenable: DemoPatientProfileStore.instance,
                                builder: (context, _) => CareIDAvatarImage(
                                  avatarUrl: DemoPatientProfileStore
                                      .instance
                                      .currentProfile
                                      .avatarAsset,
                                  width: 40,
                                  height: 40,
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            bottom: 0,
                            right: 0,
                            child: Container(
                              width: 12,
                              height: 12,
                              decoration: BoxDecoration(
                                color: const Color(0xFF22C55E),
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: Colors.white,
                                  width: 2,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Hero Digital Health Card
  Widget _buildHeroHealthCard() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(maxWidth: 440),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(32),
        gradient: const LinearGradient(
          begin: Alignment(-0.8, -0.8),
          end: Alignment(0.8, 0.8),
          colors: [Color(0xFF3F1D8B), Color(0xFF006971)],
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x553F1D8B),
            blurRadius: 36,
            spreadRadius: -8,
            offset: Offset(0, 16),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(32),
        child: Stack(
          children: [
            // Top-Right Cyan Ambient Glow Orb (Figma node 20:19555: size 256x256, blur 32px, top -64, right -64)
            Positioned(
              top: -64,
              right: -64,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(
                  width: 256,
                  height: 256,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF75F2FE).withValues(alpha: 0.28),
                  ),
                ),
              ),
            ),

            // Bottom-Left Purple Ambient Glow Orb (Figma node 20:19556: size 256x256, blur 32px, bottom -64, left -64)
            Positioned(
              bottom: -64,
              left: -64,
              child: ImageFiltered(
                imageFilter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(
                  width: 256,
                  height: 256,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF3F1D8B).withValues(alpha: 0.45),
                  ),
                ),
              ),
            ),

            // Watermark logo backdrop pattern
            Positioned(
              left: 40,
              top: 100,
              child: Opacity(
                opacity: 0.25,
                child: Image.asset(
                  'assets/images/home_card_watermark.png',
                  width: 312,
                  height: 312,
                  fit: BoxFit.contain,
                ),
              ),
            ),

            // Card Content
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Header Row: Digital Health ID & Shield + ICE Active
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      // Patient Info Column
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'DIGITAL HEALTH ID',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFCFBDFF),
                                letterSpacing: 0.7,
                              ),
                            ),
                            const SizedBox(height: 6),
                            ListenableBuilder(
                              listenable: DemoPatientProfileStore.instance,
                              builder: (context, _) {
                                final store = DemoPatientProfileStore.instance;
                                final nameText =
                                    store.currentProfile.fullName.isNotEmpty
                                    ? store.currentProfile.fullName
                                    : (store.isLoading
                                          ? 'Loading Profile...'
                                          : (store.lastError != null
                                                ? 'Profile Unavailable'
                                                : 'CareID Profile'));
                                return Text(
                                  nameText,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize:
                                        MediaQuery.sizeOf(context).width < 360
                                        ? 24
                                        : 28,
                                    fontWeight: FontWeight.w800,
                                    color: Colors.white,
                                    letterSpacing: -0.6,
                                    height: 1.15,
                                  ),
                                );
                              },
                            ),
                            const SizedBox(height: 6),
                            ListenableBuilder(
                              listenable: DemoPatientProfileStore.instance,
                              builder: (context, _) {
                                final store = DemoPatientProfileStore.instance;
                                final memberText = store.memberSince.isNotEmpty
                                    ? 'Member since ${store.memberSince}'
                                    : (store.lastError != null &&
                                              store
                                                  .currentProfile
                                                  .fullName
                                                  .isEmpty
                                          ? 'Tap to retry profile sync'
                                          : (store.isTestMode
                                                ? 'Member since 2021'
                                                : 'CareID CareID'));
                                return GestureDetector(
                                  onTap: store.lastError != null
                                      ? _initLiveSync
                                      : null,
                                  child: Text(
                                    memberText,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w400,
                                      color: const Color(0xFFE8DDFF),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),

                      // Actions Column (Shield Button & ICE Active Badge)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          // Frosted Shield Button
                          GestureDetector(
                            onTap: () {
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.accessVerification);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              width: 48,
                              height: 48,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: Colors.white.withValues(alpha: 0.10),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.20),
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x0D000000),
                                    blurRadius: 2,
                                    offset: Offset(0, 1),
                                  ),
                                ],
                              ),
                              child: Center(
                                child: SvgPicture.asset(
                                  'assets/icons/home_hero_shield.svg',
                                  width: 16,
                                  height: 20,
                                ),
                              ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          // ICE Active Red Badge
                          GestureDetector(
                            onTap: () {
                              Navigator.of(context)
                                  .pushNamed(AppRoutes.emergencyCenter);
                            },
                            behavior: HitTestBehavior.opaque,
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFBA1A1A)
                                    .withValues(alpha: 0.90),
                                borderRadius: BorderRadius.circular(9999),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x26000000),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  SvgPicture.asset(
                                    'assets/icons/home_ice_star.svg',
                                    width: 10,
                                    height: 10,
                                  ),
                                  const SizedBox(width: 6),
                                  Text(
                                    'ICE Active',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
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
                    ],
                  ),

                  const SizedBox(height: 24),

                  // Glassmorphic Sub-card (DOB, Blood Group, QR Code, Add to Wallet)
                  Container(
                    padding: const EdgeInsets.all(20),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.08),
                      borderRadius: BorderRadius.circular(24),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.20),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        // Left Column: DOB & Blood Group
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'DOB',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w400,
                                  color: const Color(0xFFCFBDFF),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              ListenableBuilder(
                                listenable: DemoPatientProfileStore.instance,
                                builder: (context, _) {
                                  final store =
                                      DemoPatientProfileStore.instance;
                                  final dobText =
                                      store
                                          .currentProfile
                                          .dateOfBirth
                                          .isNotEmpty
                                      ? store.currentProfile.dateOfBirth
                                      : (store.isLoading
                                            ? 'Loading...'
                                            : (store.lastError != null
                                                  ? 'Unavailable'
                                                  : 'Not provided'));
                                  return Text(
                                    dobText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w500,
                                      color: Colors.white,
                                    ),
                                  );
                                },
                              ),
                              const SizedBox(height: 14),
                              Text(
                                'BLOOD GROUP',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w400,
                                  color: const Color(0xFFCFBDFF),
                                  letterSpacing: 0.5,
                                ),
                              ),
                              const SizedBox(height: 2),
                              ListenableBuilder(
                                listenable: DemoPatientProfileStore.instance,
                                builder: (context, _) {
                                  final store =
                                      DemoPatientProfileStore.instance;
                                  final bgText =
                                      store.currentProfile.bloodGroup.isNotEmpty
                                      ? store.currentProfile.bloodGroup
                                      : (store.isLoading
                                            ? 'Loading...'
                                            : (store.lastError != null
                                                  ? 'Unavailable'
                                                  : 'Not provided'));
                                  return Text(
                                    bgText,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 16,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF83F3FF),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),

                        const SizedBox(width: 12),

                        // Right Column: Authentic QR Code & Add to Wallet CTA
                        Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            // QR Code (live backend qrPayload when active, clean icon fallback otherwise)
                            GestureDetector(
                              key: const Key('home_qr_code_button'),
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.qrDashboard);
                              },
                              behavior: HitTestBehavior.opaque,
                              child: ListenableBuilder(
                                listenable: Listenable.merge([
                                  QrService.instance,
                                  DemoPatientProfileStore.instance,
                                ]),
                                builder: (context, _) {
                                  final qr = QrService.instance.cachedQrMe;
                                  final payload =
                                      (qr != null && qr.isActiveAndUsable)
                                      ? (qr.effectivePayload ?? '')
                                      : DemoPatientProfileStore
                                            .instance
                                            .healthCardQrPayload
                                            .trim();
                                  if (payload.isNotEmpty) {
                                    return Container(
                                      width: 68,
                                      height: 68,
                                      padding: const EdgeInsets.all(4),
                                      decoration: BoxDecoration(
                                        color: Colors.white,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: QrImageView(
                                        key: const Key('home_live_qr_image'),
                                        data: payload,
                                        version: QrVersions.auto,
                                        size: 60,
                                        padding: EdgeInsets.zero,
                                        backgroundColor: Colors.white,
                                        eyeStyle: const QrEyeStyle(
                                          eyeShape: QrEyeShape.square,
                                          color: Colors.black,
                                        ),
                                        dataModuleStyle:
                                            const QrDataModuleStyle(
                                              dataModuleShape:
                                                  QrDataModuleShape.square,
                                              color: Colors.black,
                                            ),
                                      ),
                                    );
                                  }
                                  return Container(
                                    width: 68,
                                    height: 68,
                                    decoration: BoxDecoration(
                                      color: Colors.white.withValues(
                                        alpha: 0.14,
                                      ),
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: Colors.white.withValues(
                                          alpha: 0.25,
                                        ),
                                      ),
                                    ),
                                    child: const Icon(
                                      Icons.qr_code_2_rounded,
                                      color: Colors.white,
                                      size: 38,
                                    ),
                                  );
                                },
                              ),
                            ),

                            const SizedBox(height: 12),

                            // "Add to Wallet" Button
                            GestureDetector(
                              onTap: () {
                                Navigator.of(context)
                                    .pushNamed(AppRoutes.smartHealthCard);
                              },
                              behavior: HitTestBehavior.opaque,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 7,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withValues(alpha: 0.08),
                                  borderRadius: BorderRadius.circular(9999),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.20),
                                  ),
                                  boxShadow: const [
                                    BoxShadow(
                                      color: Color(0x1A000000),
                                      blurRadius: 4,
                                      offset: Offset(0, 2),
                                    ),
                                  ],
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    SvgPicture.asset(
                                      'assets/icons/home_wallet.svg',
                                      width: 12,
                                      height: 12,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Add to Wallet',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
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
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Provider Invitation Notice
  Widget _buildProviderInvitation() {
    return Column(
      children: [
        Text(
          'Provider not registered?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w500,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 2),
        InkWell(
          onTap: () {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  'Provider invitation sheet opening...',
                  style: GoogleFonts.plusJakartaSans(fontSize: 13),
                ),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          borderRadius: BorderRadius.circular(8),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
            child: Text(
              'Click here to invite your provider to CareID',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF3F1D8B),
                decoration: TextDecoration.underline,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Health Records Section (2x2 Bento Grid: Medical, Dental, Vision, Pets)
  Widget _buildHealthRecordsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('health_records'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildRecordCard(
                title: context.tr('medical'),
                subtitle: context.isSpanish
                    ? 'Resultados y análisis'
                    : 'Lab result & scans',
                badgeBg: const Color(0xFFE8F8FA),
                iconPath: 'assets/icons/home_medical_doc.svg',
                onTap: () => _onCategoryTapped('Medical'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildRecordCard(
                title: context.tr('dental'),
                subtitle: context.isSpanish
                    ? 'Revisiones y rayos X'
                    : 'Checkup & X-rays',
                badgeBg: const Color(0xFFFBEAEB),
                iconPath: 'assets/icons/home_dental_tooth.svg',
                onTap: () => _onCategoryTapped('Dental'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildRecordCard(
                title: context.tr('vision'),
                subtitle: context.isSpanish
                    ? 'Exámenes de vista'
                    : 'Eye Checkups',
                badgeBg: const Color(0xFFEFE8FA),
                iconPath: 'assets/icons/home_vision_eye.svg',
                onTap: () => _onCategoryTapped('Vision'),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildRecordCard(
                title: context.isSpanish ? 'Mascotas' : 'Pets',
                subtitle: context.isSpanish
                    ? 'Chequeos veterinarios'
                    : 'Pet Checkups',
                badgeBg: const Color(0xFFEFE8FA),
                iconPath: 'assets/icons/home_pet_paw.svg',
                onTap: () => _onCategoryTapped('Pets'),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Single Record Card
  Widget _buildRecordCard({
    required String title,
    required String subtitle,
    required Color badgeBg,
    required String iconPath,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 156),
        padding: EdgeInsets.all(
          MediaQuery.sizeOf(context).width < 360 ? 16 : 20,
        ),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFE7EAF5)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0F3F1D8B),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Icon Badge
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: badgeBg,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: SvgPicture.asset(iconPath, width: 20, height: 20),
              ),
            ),

            // Typography
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Quick Actions Section (2x2 Grid with identical drop shadows as Health Records)
  Widget _buildQuickActionsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('quick_actions'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildActionTile(
                title: context.tr('insurance_card'),
                subtitle: context.isSpanish
                    ? 'Bóveda de seguro'
                    : 'Secure vault upload',
                iconBg: const Color(0xFFD3E4FE),
                iconPath: 'assets/icons/home_insurance_card.svg',
                badgeWidget: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF00696B),
                    shape: BoxShape.circle,
                  ),
                ),
                onTap: () => _onQuickActionTapped('Insurance Card'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionTile(
                title: context.isSpanish
                    ? 'Añadir familiar'
                    : 'Add Family Member',
                subtitle: context.isSpanish
                    ? 'Perfil de salud'
                    : 'Secure health profile',
                iconBg: const Color(0xFFD3E4FE),
                iconPath: 'assets/icons/home_family_member.svg',
                badgeWidget: Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF00696B),
                    shape: BoxShape.circle,
                  ),
                ),
                onTap: () => _onQuickActionTapped('Add Family Member'),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildActionTile(
                title: context.tr('book_appointment'),
                subtitle: context.isSpanish
                    ? 'Clínicas y especialistas'
                    : 'Clinics & Specialists',
                iconBg: const Color(0xFFE8DDFF),
                iconPath: 'assets/icons/home_book_appt.svg',
                badgeWidget: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFF00696B),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    'PRIMARY',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ),
                onTap: () => _onQuickActionTapped('Book Appointment'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: _buildActionTile(
                title: context.isSpanish ? 'Emergencia' : 'Emergency',
                subtitle: context.isSpanish
                    ? 'Datos médicos críticos'
                    : 'Critical medical data',
                iconBg: const Color(0xFFBA1A1A),
                iconPath: 'assets/icons/home_emergency_siren.svg',
                cardBg: const Color(0xFFFFDAD6).withValues(alpha: 0.45),
                titleColor: const Color(0xFF93000A),
                subtitleColor: const Color(0xFF93000A).withValues(alpha: 0.8),
                isEmergency: true,
                badgeWidget: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: const BoxDecoration(
                        color: Color(0xFFBA1A1A),
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'SOS',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF93000A),
                      ),
                    ),
                  ],
                ),
                onTap: () =>
                    Navigator.of(context).pushNamed(AppRoutes.emergencyCenter),
              ),
            ),
          ],
        ),
      ],
    );
  }

  /// Single Action Tile
  Widget _buildActionTile({
    required String title,
    required String subtitle,
    required Color iconBg,
    required String iconPath,
    required Widget badgeWidget,
    Color cardBg = Colors.white,
    Color titleColor = const Color(0xFF0B1C30),
    Color subtitleColor = const Color(0xFF494552),
    bool isEmergency = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: 112),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: isEmergency
                  ? const Color(0x14BA1A1A)
                  : const Color(0x0F3F1D8B),
              blurRadius: 16,
              offset: const Offset(0, 6),
            ),
            const BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            // Top Row: Icon circle + Badge
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: iconBg,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: SvgPicture.asset(iconPath, width: 18, height: 18),
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(child: badgeWidget),
              ],
            ),

            const SizedBox(height: 10),

            // Typography
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: titleColor,
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: subtitleColor,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  /// Upcoming Section (Dental Appointment & Prescription Collection)
  Widget _buildUpcomingSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: const Color(0xFFE7EAF5)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A3F1D8B),
            blurRadius: 28,
            offset: Offset(0, 12),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  context.tr('upcoming'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.myAppointments);
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF3F6FF),
                    borderRadius: BorderRadius.circular(9999),
                    border: Border.all(color: const Color(0xFFE7EAF5)),
                  ),
                  child: Text(
                    context.tr('view_all'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),
          const Divider(color: Color(0xFFE7EAF5), height: 1),
          const SizedBox(height: 16),

          if (_liveUpcomingAppointments.isNotEmpty) ...[
            ..._liveUpcomingAppointments.take(2).map((apt) {
              final date = apt.appointmentDate;
              const months = [
                'JAN',
                'FEB',
                'MAR',
                'APR',
                'MAY',
                'JUN',
                'JUL',
                'AUG',
                'SEP',
                'OCT',
                'NOV',
                'DEC',
              ];
              final mStr = months[date.month - 1];
              final dStr = date.day.toString().padLeft(2, '0');
              final isCancelled = apt.status == AppointmentStatus.cancelled;
              final isCompleted = apt.status == AppointmentStatus.completed;

              return Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: _buildAppointmentCard(
                  month: mStr,
                  day: dStr,
                  dateBadgeBg: isCancelled
                      ? const Color(0xFFFFEAEA)
                      : const Color(0xFFEFE8FA),
                  monthColor: isCancelled
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF8B30E6),
                  dayColor: isCancelled
                      ? const Color(0xFF410002)
                      : const Color(0xFF28006D),
                  status: isCancelled
                      ? 'Cancelled'
                      : (isCompleted ? 'Completed' : 'Scheduled'),
                  statusBg: isCancelled
                      ? const Color(0xFFFFDAD6)
                      : const Color(0xFFDCFCE7),
                  statusColor: isCancelled
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF15803D),
                  title: '${apt.doctor.specialty} Visit',
                  details: '${apt.doctor.name} · ${apt.timeSlot}',
                  cardBg: const Color(0xFFF8F6FF),
                  onTap: () {
                    Navigator.of(context)
                        .pushNamed(
                          AppRoutes.appointmentDetails,
                          arguments: apt,
                        )
                        .then((_) {
                          if (mounted) _loadLiveAppointments();
                        });
                  },
                ),
              );
            }),
          ] else ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 20),
              child: Center(
                child: Column(
                  children: [
                    const Icon(
                      Icons.event_available_outlined,
                      size: 32,
                      color: Color(0xFF7A7583),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'No upcoming appointments scheduled',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Book a consultation with a verified specialist anytime.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF7A7583),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  /// Single Appointment Card
  Widget _buildAppointmentCard({
    required String month,
    required String day,
    required Color dateBadgeBg,
    required Color monthColor,
    required Color dayColor,
    required String status,
    required Color statusBg,
    required Color statusColor,
    required String title,
    required String details,
    required Color cardBg,
    VoidCallback? onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: cardBg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFE7EAF5)),
        ),
        child: Row(
          children: [
            // Date Badge
            Container(
              constraints: const BoxConstraints(minWidth: 52, minHeight: 60),
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
              decoration: BoxDecoration(
                color: dateBadgeBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    month,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: monthColor,
                      letterSpacing: 0.6,
                    ),
                  ),
                  Text(
                    day,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w800,
                      color: dayColor,
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(width: 14),

            // Content
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusBg,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      status,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: statusColor,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    details,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),

            // Chevron Right
            SvgPicture.asset(
              'assets/icons/home_chevron_right.svg',
              width: 8,
              height: 12,
            ),
          ],
        ),
      ),
    );
  }
}
