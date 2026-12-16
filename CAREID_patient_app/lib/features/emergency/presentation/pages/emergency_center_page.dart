import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/session/session_manager.dart';
import '../../../../core/utils/country_code_helper.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/emergency/data/emergency_contacts_service.dart';
import 'package:care_id_patient_app/features/emergency/data/nearby_hospitals_service.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';

/// Page 22: Emergency Center (Figma node 20:23956)
///
/// Features:
/// - Fixed Frosted Top App Bar with back navigation, title, and patient avatar
/// - Hero SOS section with 128x128 pulsing crimson button and subtitle
/// - Bento Layout for Medical ID & Emergency Contacts:
///   - Medical ID Quick View Card with digital card image, blood group, allergies, and donor/condition tags
///   - Emergency Contacts section backed by PostgreSQL with add, edit, delete, primary ICE, and call actions
/// - Nearby Hospitals Map Widget with map preview, "Closest Facility" floating badge, wait times, and "Get Directions" CTA
/// - Persistent CareID Bottom Navigation Bar
enum SosFlowState {
  idle,
  fetchingPrimaryContact,
  countdown,
  openingDialer,
  dialerOpened,
  failed,
}

class EmergencyCenterPage extends StatefulWidget {
  final EmergencyContactsService? contactsService;
  final DemoPatientProfileStore? profileStore;
  final NearbyHospitalsService? nearbyHospitalsService;
  final Future<DeviceCoordinates> Function()? locationProvider;
  final Future<bool> Function(Uri uri)? directionsLauncher;
  final Future<bool> Function(Uri telUri)? sosDialerLauncher;

  const EmergencyCenterPage({
    super.key,
    this.contactsService,
    this.profileStore,
    this.nearbyHospitalsService,
    this.locationProvider,
    this.directionsLauncher,
    this.sosDialerLauncher,
  });

  @override
  State<EmergencyCenterPage> createState() => _EmergencyCenterPageState();
}

class _EmergencyCenterPageState extends State<EmergencyCenterPage>
    with SingleTickerProviderStateMixin {
  late AnimationController _pulseController;
  late Animation<double> _pulseAnimation;
  final GlobalKey _contactsSectionKey = GlobalKey();

  EmergencyContactsService get _contactsService =>
      widget.contactsService ?? EmergencyContactsService.instance;
  DemoPatientProfileStore get _profileStore =>
      widget.profileStore ?? DemoPatientProfileStore.instance;
  NearbyHospitalsService get _nearbyHospitalsService =>
      widget.nearbyHospitalsService ?? NearbyHospitalsService.instance;

  List<EmergencyContactItem> _contacts = [];
  bool _isLoadingContacts = true;
  String? _contactsError;
  bool _isLoadingProfile = false;
  String? _profileError;
  bool _isSosFlowActive = false;
  SosFlowState _sosState = SosFlowState.idle;

  DeviceCoordinates? _currentLocation;
  List<NearbyHospital> _nearbyHospitals = [];
  NearbyHospital? _selectedHospital;
  bool _isLoadingHospitals = false;
  NearbyHospitalsFailureKind? _hospitalsFailureKind;
  String? _hospitalsError;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1500),
    );

    _pulseAnimation = Tween<double>(begin: 1.0, end: 1.08).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );

    // Run continuous pulse animation on device/emulator, avoiding blocking pumpAndSettle in tests
    if (WidgetsBinding.instance.runtimeType.toString() != 'AutomatedTestWidgetsFlutterBinding') {
      _pulseController.repeat(reverse: true);
    } else {
      _pulseController.value = 1.0;
    }

    _profileStore.addListener(_onProfileChanged);
    if (!_profileStore.isTestMode) {
      _loadProfile();
    }
    _loadContacts();
    _loadNearbyHospitals();
  }

  Future<void> _loadNearbyHospitals() async {
    if (mounted) {
      setState(() {
        _isLoadingHospitals = true;
        _hospitalsError = null;
        _hospitalsFailureKind = null;
      });
    }

    if (widget.locationProvider == null) {
      if (!mounted) return;
      setState(() {
        _isLoadingHospitals = false;
        _hospitalsFailureKind = NearbyHospitalsFailureKind.notConfigured;
        _hospitalsError =
            'Live Google Maps & nearby hospital discovery require Google Maps Platform API keys (Maps SDK for Android + server-side GOOGLE_PLACES_API_KEY).';
      });
      return;
    }

    try {
      final coords = await widget.locationProvider!();
      final list = await _nearbyHospitalsService.fetchNearbyHospitals(
        latitude: coords.latitude,
        longitude: coords.longitude,
      );
      if (!mounted) return;
      setState(() {
        _currentLocation = coords;
        _nearbyHospitals = list;
        _selectedHospital = list.isNotEmpty ? list.first : null;
        _isLoadingHospitals = false;
      });
    } on NearbyHospitalsException catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingHospitals = false;
        _hospitalsFailureKind = e.kind;
        _hospitalsError = e.message;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoadingHospitals = false;
        _hospitalsFailureKind = NearbyHospitalsFailureKind.apiError;
        _hospitalsError = 'Unable to load nearby hospitals right now. Please try again.';
      });
    }
  }

  void _onProfileChanged() {
    if (!mounted) return;
    setState(() {});
  }

  Future<void> _loadProfile() async {
    if (mounted) {
      setState(() {
        _isLoadingProfile = true;
        _profileError = null;
      });
    }
    final ok = await _profileStore.loadFromBackend();
    if (!mounted) return;
    setState(() {
      _isLoadingProfile = false;
      _profileError = ok ? null : (_profileStore.lastError ?? 'Unable to load patient profile.');
    });
  }

  Future<void> _loadContacts() async {
    if (mounted) {
      setState(() {
        _isLoadingContacts = true;
        _contactsError = null;
      });
    }
    try {
      final list = await _contactsService.listContacts();
      if (!mounted) return;
      setState(() {
        _contacts = list;
        _isLoadingContacts = false;
      });
    } on EmergencyContactsException catch (e) {
      if (!mounted) return;
      setState(() {
        _contactsError = e.message;
        _isLoadingContacts = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _contactsError = 'Unable to load emergency contacts. Please try again.';
        _isLoadingContacts = false;
      });
    }
  }

  ScaffoldMessengerState? _scaffoldMessenger;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scaffoldMessenger = ScaffoldMessenger.maybeOf(context);
  }

  @override
  void deactivate() {
    final messenger = _scaffoldMessenger;
    if (messenger != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (messenger.mounted) {
          messenger.clearSnackBars();
        }
      });
    }
    super.deactivate();
  }

  @override
  void dispose() {
    _profileStore.removeListener(_onProfileChanged);
    _pulseController.dispose();
    super.dispose();
  }

  // Action Handlers
  void _scrollToEmergencyContacts() {
    final targetContext = _contactsSectionKey.currentContext;
    if (targetContext != null) {
      Scrollable.ensureVisible(
        targetContext,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeInOut,
      );
    }
  }

  String? _sanitizeDialablePhone(String rawPhone) {
    final trimmed = rawPhone.trim();
    if (trimmed.isEmpty) return null;
    final hasPlus = trimmed.startsWith('+');
    final digits = trimmed.replaceAll(RegExp(r'\D'), '');
    if (digits.length < 7 || digits.length > 15) return null;
    final normalized = hasPlus ? '+$digits' : digits;
    if (hasPlus && !CountryCodeHelper.isValidE164(normalized)) {
      // Allow valid synthetic E.164 lengths only if digits are 7-15 and start with non-zero country code.
      if (digits.startsWith('0')) return null;
    }
    return normalized;
  }

  Future<void> _handleSosTap() async {
    if (_isSosFlowActive) return;

    if (!_profileStore.isTestMode) {
      final token = SessionManager.instance.accessToken;
      if (token == null || token.isEmpty) {
        _showSnack('Please sign in again to use Emergency SOS.', isError: true);
        return;
      }
    }

    setState(() {
      _isSosFlowActive = true;
      _sosState = SosFlowState.fetchingPrimaryContact;
    });

    List<EmergencyContactItem> latestContacts;
    try {
      latestContacts = await _contactsService.listContacts();
      if (!mounted) {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
        return;
      }
      setState(() {
        _contacts = latestContacts;
        _contactsError = null;
        _isLoadingContacts = false;
      });
    } on EmergencyContactsException catch (e) {
      if (mounted) {
        _showSnack(e.message, isError: true);
        setState(() {
          _isSosFlowActive = false;
          _sosState = SosFlowState.idle;
        });
      } else {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
      }
      return;
    } catch (_) {
      if (mounted) {
        _showSnack(
          'Unable to load emergency contacts. Please try again.',
          isError: true,
        );
        setState(() {
          _isSosFlowActive = false;
          _sosState = SosFlowState.idle;
        });
      } else {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
      }
      return;
    }

    EmergencyContactItem? primary;
    for (final c in latestContacts) {
      if (c.isPrimary) {
        primary = c;
        break;
      }
    }

    if (primary == null) {
      setState(() {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'No primary emergency contact is configured. Add one in Emergency Contacts.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 4),
          action: SnackBarAction(
            label: 'Contacts',
            textColor: Colors.white,
            onPressed: _scrollToEmergencyContacts,
          ),
        ),
      );
      return;
    }

    final dialablePhone = _sanitizeDialablePhone(primary.phone);
    if (dialablePhone == null) {
      setState(() {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
      });
      _showSnack(
        'Your primary emergency contact has an invalid phone number.',
        isError: true,
      );
      return;
    }

    setState(() => _sosState = SosFlowState.countdown);

    final dialer = widget.sosDialerLauncher ?? (Uri telUri) => launchUrl(telUri);
    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      enableDrag: false,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(28)),
      ),
      builder: (sheetContext) => _SosAlertBottomSheet(
        contactName: primary!.name,
        contactPhone: dialablePhone,
        onCancel: () => Navigator.of(sheetContext).pop(),
        onLaunchDialer: (telUri) => dialer(telUri),
        onStateChanged: (next) {
          if (mounted) {
            setState(() => _sosState = next);
          }
        },
      ),
    ).whenComplete(() {
      if (mounted) {
        setState(() {
          _isSosFlowActive = false;
          _sosState = SosFlowState.idle;
        });
      } else {
        _isSosFlowActive = false;
        _sosState = SosFlowState.idle;
      }
    });
  }

  Future<void> _callContact(String name, String phone) async {
    final cleaned = phone.replaceAll(RegExp(r'[^\d+]'), '');
    final uri = Uri(scheme: 'tel', path: cleaned.isNotEmpty ? cleaned : phone);
    try {
      final launched = await launchUrl(uri);
      if (launched) return;
    } catch (_) {
      // Fallback snackbar below when dialer is unavailable (e.g. tablets/tests).
    }
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Unable to open dialer for $name ($phone)',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: isError ? const Color(0xFFBA1A1A) : const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 3),
      ),
    );
  }

  Future<void> _openContactFormSheet({EmergencyContactItem? existing}) async {
    final saved = await showModalBottomSheet<bool>(
      context: context,
      backgroundColor: Colors.white,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (sheetContext) => _EmergencyContactFormSheet(
        existing: existing,
        isFirstContact: _contacts.isEmpty && existing == null,
        contactsService: _contactsService,
      ),
    );
    if (saved == true) {
      await _loadContacts();
      _showSnack(
        existing == null
            ? 'Emergency contact added.'
            : 'Emergency contact updated.',
      );
    }
  }

  Future<void> _confirmDeleteContact(EmergencyContactItem contact) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Remove Emergency Contact?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          'Remove ${contact.name} (${contact.phone}) from your emergency contacts?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              'Remove',
              style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
            ),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    try {
      await _contactsService.deleteContact(contact.id);
      await _loadContacts();
      _showSnack('Emergency contact removed.');
    } on EmergencyContactsException catch (e) {
      _showSnack(e.message, isError: true);
    } catch (_) {
      _showSnack('Unable to remove emergency contact.', isError: true);
    }
  }

  Future<void> _handleGetDirections() async {
    final hospital = _selectedHospital;
    if (hospital == null) return;
    final uri = buildGoogleMapsDirectionsUri(
      hospital: hospital,
      origin: _currentLocation,
    );
    try {
      final launcher = widget.directionsLauncher ??
          (Uri target) => launchUrl(target, mode: LaunchMode.externalApplication);
      final launched = await launcher(uri);
      if (launched) return;
    } catch (_) {
      // Handled by error snackbar below.
    }
    _showSnack('Unable to open Google Maps directions.', isError: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // 1. Main Scrollable Content
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              key: const Key('emergency_scroll_view'),
              physics: const BouncingScrollPhysics(),
              padding: const EdgeInsets.only(top: 72, bottom: 120),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Section 1: Hero SOS Button & Subtitle (Figma node 20:23998)
                        _buildSosSection(),

                        const SizedBox(height: 32),

                        // Section 2: Medical ID Quick View Card (Figma node 20:24012)
                        _buildMedicalIdCard(),

                        const SizedBox(height: 24),

                        // Section 3: Emergency Contacts Section (Figma node 20:24036)
                        _buildEmergencyContactsSection(),

                        const SizedBox(height: 24),

                        // Section 4: Nearby Hospitals Map Widget (Figma node 20:24067)
                        _buildNearbyHospitalsWidget(),

                        const SizedBox(height: 32),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // 2. Fixed Frosted Top App Bar (Figma node 20:23987)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),

          // 3. Persistent Unified Bottom Navigation Bar (Figma node 20:23957)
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

  /// Fixed Frosted Top App Bar (Figma node 20:23987)
  Widget _buildTopAppBar() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          height: 64 + MediaQuery.of(context).padding.top,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.30),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x05000000),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left Group: Back Chevron + "Emergency Center" Title
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: const BoxDecoration(
                          color: Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/qr_preview_back.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Emergency Center',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                          letterSpacing: -0.2,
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

              // Right Group: Patient Avatar with soft purple border
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFD3E4FE),
                  border: Border.all(
                    color: const Color(0xFFE8DDFF),
                    width: 2.0,
                  ),
                ),
                child: ClipOval(
                  child: CareIDAvatarImage(
                    key: ValueKey('ec_topbar_avatar_${_profileStore.avatarAsset}'),
                    avatarUrl: _profileStore.avatarAsset,
                    width: 40,
                    height: 40,
                    fit: BoxFit.cover,
                    placeholder: _buildInitialsAvatar(_profileStore.fullName, size: 40),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Section 1: Hero SOS Trigger (Figma node 20:23998)
  Widget _buildSosSection() {
    return Center(
      child: Column(
        children: [
          const SizedBox(height: 12),

          // Pulsing 128x128 SOS Trigger Button (Figma node 20:24001)
          ScaleTransition(
            scale: _pulseAnimation,
            child: GestureDetector(
              key: const Key('emergency_sos_button'),
              onTap: _sosState == SosFlowState.fetchingPrimaryContact
                  ? null
                  : _handleSosTap,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 128,
                height: 128,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: const Color(0xFFBA1A1A),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33BA1A1A),
                      blurRadius: 24,
                      spreadRadius: 4,
                      offset: Offset(0, 8),
                    ),
                    BoxShadow(
                      color: Color(0x1A000000),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      'assets/icons/emergency_sos_radar.svg',
                      width: 23.3,
                      height: 36,
                      colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'SOS',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        letterSpacing: -0.8,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          const SizedBox(height: 24),

          // Subtitle Instruction (Figma node 20:24010)
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: Text(
              'Tap once to trigger emergency\nprotocols and alert your contacts.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF494552),
                height: 24 / 16,
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _initialsFromName(String name) {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((p) => p.isNotEmpty)
        .toList();
    if (parts.isEmpty) return '';
    if (parts.length == 1) return parts[0][0].toUpperCase();
    return '${parts.first[0]}${parts.last[0]}'.toUpperCase();
  }

  Widget _buildInitialsAvatar(String name, {required double size}) {
    final initials = _initialsFromName(name);
    return Container(
      width: size,
      height: size,
      color: const Color(0xFFE8DDFF),
      alignment: Alignment.center,
      child: initials.isNotEmpty
          ? Text(
              initials,
              style: GoogleFonts.plusJakartaSans(
                fontSize: size * 0.36,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            )
          : Icon(
              Icons.person_outline_rounded,
              size: size * 0.52,
              color: const Color(0xFF28006D),
            ),
    );
  }

  Widget _buildMedicalCardPhotoPlaceholder(String name) {
    final initials = _initialsFromName(name);
    return Container(
      width: double.infinity,
      color: const Color(0xFFEFF4FF),
      alignment: Alignment.center,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 88,
            height: 88,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
              color: Color(0xFFE8DDFF),
            ),
            alignment: Alignment.center,
            child: initials.isNotEmpty
                ? Text(
                    initials,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 32,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  )
                : const Icon(
                    Icons.person_outline_rounded,
                    size: 44,
                    color: Color(0xFF28006D),
                  ),
          ),
          const SizedBox(height: 12),
          Text(
            'No profile photo uploaded',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  /// Section 2 - Card 1: Medical ID Quick View Card (Figma node 20:24012)
  Widget _buildMedicalIdCard() {
    final store = _profileStore;
    final profile = store.currentProfile;
    final hasAnyProfileData = profile.fullName.trim().isNotEmpty ||
        profile.dateOfBirth.trim().isNotEmpty ||
        profile.bloodGroup.trim().isNotEmpty;

    if (_isLoadingProfile && !hasAnyProfileData) {
      return _buildContactsStateCard(
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Color(0xFF28006D),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Loading patient profile...',
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF494552),
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (_profileError != null && !hasAnyProfileData) {
      return _buildContactsStateCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              _profileError!,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFFBA1A1A),
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              key: const Key('ec_profile_retry_button'),
              onPressed: _loadProfile,
              icon: const Icon(Icons.refresh, size: 16),
              label: const Text('Retry'),
              style: TextButton.styleFrom(
                foregroundColor: const Color(0xFF28006D),
                padding: EdgeInsets.zero,
              ),
            ),
          ],
        ),
      );
    }

    final displayName = profile.fullName.trim().isNotEmpty
        ? profile.fullName.trim()
        : 'Not recorded';
    final displayDob = profile.dateOfBirth.trim().isNotEmpty
        ? profile.dateOfBirth.trim()
        : 'Not recorded';
    final displayBlood = profile.bloodGroup.trim().isNotEmpty
        ? profile.bloodGroup.trim()
        : 'Not recorded';

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFCBC4D4),
          width: 1.0,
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
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Authenticated Patient Profile Photo (falls back to clean initials/person placeholder)
            AspectRatio(
              aspectRatio: 356 / 477.14,
              child: CareIDAvatarImage(
                key: ValueKey('ec_card_photo_${profile.avatarAsset}'),
                avatarUrl: profile.avatarAsset,
                width: double.infinity,
                fit: BoxFit.cover,
                placeholder: _buildMedicalCardPhotoPlaceholder(profile.fullName),
              ),
            ),

            // Card Information Details (Figma node 20:24015)
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Row: Name/DOB and Blood Group Badge
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 24,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF28006D),
                                height: 32 / 24,
                              ),
                            ),
                            Text(
                              'DOB: $displayDob',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w400,
                                color: const Color(0xFF494552),
                                height: 24 / 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Blood Group Pill Badge (Figma node 20:24021)
                      Flexible(
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFFDAD6),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            'Blood: $displayBlood',
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFBA1A1A),
                              height: 22 / 14,
                            ),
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

  /// Section 2 - Sub-Component 2: Emergency Contacts Section (Figma node 20:24036)
  Widget _buildEmergencyContactsSection() {
    return Column(
      key: _contactsSectionKey,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Emergency Contacts',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                    height: 28 / 20,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: TextButton.icon(
                  key: const Key('add_emergency_contact_button'),
                  onPressed: () => _openContactFormSheet(),
                  icon: const Icon(Icons.add, size: 16, color: Color(0xFF28006D)),
                  label: Text(
                    'Add Emergency Contact',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                  style: TextButton.styleFrom(
                    backgroundColor: const Color(0xFFE8DDFF),
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        if (_isLoadingContacts)
          _buildContactsStateCard(
            child: Row(
              children: [
                const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                    strokeWidth: 2,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Loading emergency contacts...',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_contactsError != null)
          _buildContactsStateCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _contactsError!,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFFBA1A1A),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 10),
                TextButton.icon(
                  onPressed: _loadContacts,
                  icon: const Icon(Icons.refresh, size: 16),
                  label: const Text('Retry'),
                  style: TextButton.styleFrom(
                    foregroundColor: const Color(0xFF28006D),
                    padding: EdgeInsets.zero,
                  ),
                ),
              ],
            ),
          )
        else if (_contacts.isEmpty)
          _buildContactsStateCard(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'No emergency contacts added yet.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add a trusted person so CareID can show who to call first in an emergency.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: () => _openContactFormSheet(),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('+ Add Emergency Contact'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          for (int i = 0; i < _contacts.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            _buildContactCard(contact: _contacts[i]),
          ],
      ],
    );
  }

  Widget _buildContactsStateCard({required Widget child}) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFCBC4D4),
          width: 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: child,
    );
  }

  Widget _buildContactCard({
    required EmergencyContactItem contact,
  }) {
    final isPrimary = contact.isPrimary;
    final iconPath = isPrimary
        ? 'assets/icons/emergency_ice_user_primary.svg'
        : 'assets/icons/emergency_ice_user_secondary.svg';
    final iconBgColor =
        isPrimary ? const Color(0xFFE8DDFF) : const Color(0xFFDCE9FF);
    final callBtnBgColor =
        isPrimary ? const Color(0xFF006971) : const Color(0xFF75F2FE);
    final callBtnIconPath = isPrimary
        ? 'assets/icons/emergency_call_primary.svg'
        : 'assets/icons/emergency_call_secondary.svg';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isPrimary ? const Color(0xFF28006D).withValues(alpha: 0.35) : const Color(0xFFCBC4D4),
          width: isPrimary ? 1.2 : 1.0,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // User Icon Circle
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: iconBgColor,
                ),
                child: Center(
                  child: SvgPicture.asset(
                    iconPath,
                    width: 16,
                    height: 16,
                  ),
                ),
              ),
              const SizedBox(width: 14),

              // Name, Primary badge, Relationship, Phone
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            contact.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                              color: isPrimary
                                  ? const Color(0xFF28006D)
                                  : const Color(0xFF0B1C30),
                              height: 22 / 16,
                            ),
                          ),
                        ),
                        if (isPrimary) ...[
                          const SizedBox(width: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE8DDFF),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              'PRIMARY',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF28006D),
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      contact.relationship,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      contact.phone,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 8),

              // Call Action Button
              GestureDetector(
                onTap: () => _callContact(contact.name, contact.phone),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: callBtnBgColor,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1A000000),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Center(
                    child: SvgPicture.asset(
                      callBtnIconPath,
                      width: 15,
                      height: 15,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                key: Key('edit_contact_${contact.id}'),
                onPressed: () => _openContactFormSheet(existing: contact),
                icon: const Icon(Icons.edit_outlined, size: 16),
                label: const Text('Edit'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF28006D),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                key: Key('delete_contact_${contact.id}'),
                onPressed: () => _confirmDeleteContact(contact),
                icon: const Icon(Icons.delete_outline, size: 16),
                label: const Text('Delete'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFFBA1A1A),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Section 3: Nearby Hospitals Card (dynamic Google Places + external Google Maps directions)
  Widget _buildNearbyHospitalsWidget() {
    final selected = _selectedHospital;

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFCBC4D4),
          width: 1.0,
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
        borderRadius: BorderRadius.circular(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header / Map status frame preserving existing 192dp card geometry
            Container(
              width: double.infinity,
              height: 192,
              decoration: const BoxDecoration(
                color: Color(0xFFEFF4FF),
              ),
              child: Stack(
                children: [
                  Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      child: _isLoadingHospitals
                          ? Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const SizedBox(
                                  width: 24,
                                  height: 24,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2.5,
                                    color: Color(0xFF006971),
                                  ),
                                ),
                                const SizedBox(height: 10),
                                Text(
                                  'Finding nearby hospitals...',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: const Color(0xFF494552),
                                  ),
                                ),
                              ],
                            )
                          : _hospitalsError != null
                              ? Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      _hospitalsFailureKind ==
                                              NearbyHospitalsFailureKind.gpsDisabled
                                          ? Icons.location_off_outlined
                                          : Icons.map_outlined,
                                      size: 32,
                                      color: const Color(0xFF006971),
                                    ),
                                    const SizedBox(height: 8),
                                    Text(
                                      _hospitalsError!,
                                      textAlign: TextAlign.center,
                                      maxLines: 3,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                                  ],
                                )
                              : selected != null
                                  ? Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.local_hospital_rounded,
                                          size: 38,
                                          color: Color(0xFF006971),
                                        ),
                                        const SizedBox(height: 8),
                                        Text(
                                          '${_nearbyHospitals.length} nearby ${_nearbyHospitals.length == 1 ? 'hospital' : 'hospitals'} found',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF28006D),
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'Coords: ${selected.latitude.toStringAsFixed(4)}, ${selected.longitude.toStringAsFixed(4)}',
                                          textAlign: TextAlign.center,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12,
                                            color: const Color(0xFF494552),
                                          ),
                                        ),
                                      ],
                                    )
                                  : Text(
                                      'Nearby hospitals could not be found. Try again.',
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w500,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                    ),
                  ),
                  Positioned(
                    top: 16,
                    left: 16,
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(9999),
                      child: BackdropFilter(
                        filter: ImageFilter.blur(sigmaX: 6, sigmaY: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.90),
                            borderRadius: BorderRadius.circular(9999),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x0D000000),
                                blurRadius: 2,
                                offset: Offset(0, 1),
                              ),
                            ],
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: Color(0xFF006971),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                'Closest Facility',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF006971),
                                  height: 14 / 12,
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

            // Facility Details and CTA
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (selected != null) ...[
                    Text(
                      selected.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                        height: 28 / 20,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SvgPicture.asset(
                          'assets/icons/emergency_location_pin.svg',
                          width: 12,
                          height: 15,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Approximately ${selected.distanceKm.toStringAsFixed(1)} km away (straight-line)',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF494552),
                              height: 20 / 14,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (selected.openNow != null) ...[
                      const SizedBox(height: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: selected.openNow!
                              ? const Color(0xFF75F2FE)
                              : const Color(0xFFFFDAD6),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          selected.openNow!
                              ? 'Reported open now (verify emergency hours)'
                              : 'Reported closed now',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: selected.openNow!
                                ? const Color(0xFF006D76)
                                : const Color(0xFF93000A),
                          ),
                        ),
                      ),
                    ],
                    if (_nearbyHospitals.length > 1) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: _nearbyHospitals
                            .take(4)
                            .map(
                              (h) => ChoiceChip(
                                label: Text(
                                  h.name,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                selected: h.placeId == selected.placeId,
                                onSelected: (_) => setState(() => _selectedHospital = h),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                    const SizedBox(height: 20),
                    GestureDetector(
                      key: const Key('get_directions_button'),
                      onTap: _handleGetDirections,
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: double.infinity,
                        height: 48,
                        decoration: BoxDecoration(
                          color: const Color(0xFF006971),
                          borderRadius: BorderRadius.circular(9999),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x1A006971),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            SvgPicture.asset(
                              'assets/icons/emergency_directions_arrow.svg',
                              width: 16.67,
                              height: 16.67,
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Get Directions',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                                height: 24 / 16,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ] else ...[
                    Text(
                      _hospitalsError ??
                          'Nearby hospitals could not be found. Try again.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      key: const Key('nearby_hospitals_retry_button'),
                      onPressed: _loadNearbyHospitals,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Retry'),
                      style: TextButton.styleFrom(
                        foregroundColor: const Color(0xFF006971),
                        padding: EdgeInsets.zero,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Modal Bottom Sheet displayed when SOS Button is activated
class _SosAlertBottomSheet extends StatefulWidget {
  final String contactName;
  final String contactPhone;
  final VoidCallback onCancel;
  final Future<bool> Function(Uri telUri) onLaunchDialer;
  final ValueChanged<SosFlowState> onStateChanged;

  const _SosAlertBottomSheet({
    required this.contactName,
    required this.contactPhone,
    required this.onCancel,
    required this.onLaunchDialer,
    required this.onStateChanged,
  });

  @override
  State<_SosAlertBottomSheet> createState() => _SosAlertBottomSheetState();
}

class _SosAlertBottomSheetState extends State<_SosAlertBottomSheet>
    with WidgetsBindingObserver {
  int _secondsRemaining = 3;
  Timer? _countdownTimer;
  SosFlowState _sheetState = SosFlowState.countdown;
  bool _cancelled = false;
  bool _dispatched = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startCountdown();
  }

  void _startCountdown() {
    _cancelTimer();
    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _cancelled || _dispatched) {
        timer.cancel();
        return;
      }
      if (_secondsRemaining > 1) {
        setState(() => _secondsRemaining--);
      } else {
        timer.cancel();
        _initiateDialerHandoff();
      }
    });
  }

  void _cancelTimer() {
    _countdownTimer?.cancel();
    _countdownTimer = null;
  }

  void _handleCancel() {
    if (_cancelled || _dispatched) return;
    _cancelled = true;
    _cancelTimer();
    widget.onCancel();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      if (!_dispatched && !_cancelled && _sheetState == SosFlowState.countdown) {
        _cancelled = true;
        _cancelTimer();
        if (mounted) {
          widget.onCancel();
        }
      }
    }
  }

  Future<void> _initiateDialerHandoff() async {
    if (_cancelled || _dispatched || !mounted) return;
    _dispatched = true;
    setState(() {
      _sheetState = SosFlowState.openingDialer;
      _errorMessage = null;
    });
    widget.onStateChanged(SosFlowState.openingDialer);

    final telUri = Uri(scheme: 'tel', path: widget.contactPhone);
    bool launched = false;
    try {
      launched = await widget.onLaunchDialer(telUri);
    } catch (_) {
      launched = false;
    }

    if (!mounted) return;
    if (launched) {
      setState(() {
        _sheetState = SosFlowState.dialerOpened;
      });
      widget.onStateChanged(SosFlowState.dialerOpened);
    } else {
      setState(() {
        _dispatched = false;
        _sheetState = SosFlowState.failed;
        _errorMessage =
            'Unable to open phone dialer. You can retry or dial the number manually.';
      });
      widget.onStateChanged(SosFlowState.failed);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _cancelTimer();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isCountdown = _sheetState == SosFlowState.countdown;
    final isOpening = _sheetState == SosFlowState.openingDialer;
    final isOpened = _sheetState == SosFlowState.dialerOpened;
    final isFailed = _sheetState == SosFlowState.failed;

    return SafeArea(
      top: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 64,
              height: 64,
              decoration: BoxDecoration(
                color: isOpened ? const Color(0xFFDCE9FF) : const Color(0xFFFFDAD6),
                shape: BoxShape.circle,
              ),
              child: Center(
                child: Icon(
                  isOpened
                      ? Icons.phone_forwarded_rounded
                      : Icons.warning_amber_rounded,
                  color: isOpened ? const Color(0xFF006971) : const Color(0xFFBA1A1A),
                  size: 34,
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'Emergency SOS',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 22,
                fontWeight: FontWeight.w700,
                color: const Color(0xFFBA1A1A),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              isOpened
                  ? 'Dialer opened. Tap Call on your phone to connect.'
                  : 'Calling Emergency Contact',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 14),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FF),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFCBC4D4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Contact: ${widget.contactName}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Number: ${widget.contactPhone}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 18),
            if (isCountdown) ...[
              Text(
                '$_secondsRemaining',
                key: const Key('sos_countdown_value'),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 48,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFFBA1A1A),
                  height: 1.0,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Calling in $_secondsRemaining ${_secondsRemaining == 1 ? 'second' : 'seconds'}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
            ] else if (isOpening) ...[
              const SizedBox(
                width: 28,
                height: 28,
                child: CircularProgressIndicator(
                  strokeWidth: 2.5,
                  color: Color(0xFF006971),
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'Opening phone dialer...',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF494552),
                ),
              ),
            ] else if (isFailed && _errorMessage != null) ...[
              Text(
                _errorMessage!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFFBA1A1A),
                ),
              ),
            ],
            const SizedBox(height: 20),
            if (isCountdown)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  key: const Key('sos_cancel_button'),
                  onPressed: _handleCancel,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFFBA1A1A),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 15),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                  ),
                  child: Text(
                    'CANCEL',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              )
            else if (isFailed)
              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed: widget.onCancel,
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Close'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('sos_retry_button'),
                      onPressed: _initiateDialerHandoff,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF006971),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Retry'),
                    ),
                  ),
                ],
              )
            else if (isOpened)
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: widget.onCancel,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  child: const Text('Close'),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _EmergencyContactFormSheet extends StatefulWidget {
  final EmergencyContactItem? existing;
  final bool isFirstContact;
  final EmergencyContactsService contactsService;

  const _EmergencyContactFormSheet({
    required this.existing,
    required this.isFirstContact,
    required this.contactsService,
  });

  @override
  State<_EmergencyContactFormSheet> createState() =>
      _EmergencyContactFormSheetState();
}

class _EmergencyContactFormSheetState
    extends State<_EmergencyContactFormSheet> {
  static const List<String> _relationships = [
    'Spouse',
    'Parent',
    'Sibling',
    'Child',
    'Friend',
    'Guardian',
    'Caregiver',
    'Other',
  ];

  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _phoneController;
  late CountryCodeItem _selectedCountry;
  late String _relationship;
  late bool _isPrimary;
  bool _isSaving = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.existing?.name ?? '');

    final existingPhone = widget.existing?.phone.trim() ?? '';
    if (existingPhone.isNotEmpty) {
      final inferred = CountryCodeHelper.inferCountryFromE164(existingPhone);
      if (inferred != null) {
        _selectedCountry = inferred;
        _phoneController = TextEditingController(
          text: CountryCodeHelper.nationalNumberFromE164(existingPhone, inferred),
        );
      } else {
        _selectedCountry = _defaultCountry();
        _phoneController = TextEditingController(text: existingPhone);
      }
    } else {
      _selectedCountry = _defaultCountry();
      _phoneController = TextEditingController();
    }

    final existingRel = widget.existing?.relationship ?? '';
    if (_relationships.contains(existingRel)) {
      _relationship = existingRel;
    } else if (existingRel.isNotEmpty) {
      _relationship = 'Other';
    } else {
      _relationship = _relationships.first;
    }
    _isPrimary = widget.existing?.isPrimary ?? widget.isFirstContact;
  }

  CountryCodeItem _defaultCountry() {
    final sessionPhone = SessionManager.instance.phone.trim();
    if (sessionPhone.isNotEmpty) {
      final inferred = CountryCodeHelper.inferCountryFromE164(sessionPhone);
      if (inferred != null) return inferred;
    }
    return CountryCodeHelper.byIso('US') ?? CountryCodeHelper.allCountries.first;
  }

  NormalizedPhoneResult _normalizePhoneInput(String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.startsWith('+')) {
      final inferred = CountryCodeHelper.inferCountryFromE164(trimmed);
      if (inferred != null) {
        final national = CountryCodeHelper.nationalNumberFromE164(trimmed, inferred);
        return CountryCodeHelper.normalizeAndValidate(
          countryCode: inferred.dialCode,
          rawMobile: national,
          isoCode: inferred.isoCode,
        );
      }
    }
    return CountryCodeHelper.normalizeAndValidate(
      countryCode: _selectedCountry.dialCode,
      rawMobile: trimmed,
      isoCode: _selectedCountry.isoCode,
    );
  }

  Future<void> _pickCountry() async {
    if (_isSaving) return;
    final picked = await CountryCodeHelper.showCountryPickerSheet(
      context,
      currentIso: _selectedCountry.isoCode,
    );
    if (picked != null && mounted) {
      setState(() => _selectedCountry = picked);
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    _phoneController.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_isSaving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final phoneResult = _normalizePhoneInput(_phoneController.text);
    if (!phoneResult.isValid) {
      setState(() {
        _submitError = phoneResult.errorMessage ?? 'Please enter a valid mobile number.';
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _submitError = null;
    });

    try {
      if (widget.existing == null) {
        await widget.contactsService.createContact(
          name: _nameController.text.trim(),
          phone: phoneResult.normalizedE164,
          relationship: _relationship,
          isPrimary: _isPrimary,
        );
      } else {
        await widget.contactsService.updateContact(
          id: widget.existing!.id,
          name: _nameController.text.trim(),
          phone: phoneResult.normalizedE164,
          relationship: _relationship,
          isPrimary: _isPrimary,
        );
      }
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } on EmergencyContactsException catch (e) {
      if (!mounted) return;
      setState(() {
        _submitError = e.message;
        _isSaving = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _submitError = 'Unable to save emergency contact. Please try again.';
        _isSaving = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existing != null;
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomInset),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFCBC4D4),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isEdit ? 'Edit Emergency Contact' : 'Add Emergency Contact',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              const SizedBox(height: 16),

              if (_submitError != null) ...[
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDAD6),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    _submitError!,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF93000A),
                    ),
                  ),
                ),
              ],

              TextFormField(
                key: const Key('ec_name_field'),
                controller: _nameController,
                textCapitalization: TextCapitalization.words,
                decoration: InputDecoration(
                  labelText: 'Contact Name *',
                  hintText: 'Full name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Contact name is required.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 14),

              Text(
                'Mobile Number *',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  InkWell(
                    key: const Key('ec_country_code_selector'),
                    onTap: _isSaving ? null : _pickCountry,
                    borderRadius: BorderRadius.circular(12),
                    child: Container(
                      height: 56,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        border: Border.all(color: const Color(0xFF7A757F)),
                        borderRadius: BorderRadius.circular(12),
                        color: Colors.white,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            _selectedCountry.flag,
                            style: const TextStyle(fontSize: 18),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _selectedCountry.dialCode,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(width: 2),
                          const Icon(
                            Icons.arrow_drop_down,
                            size: 20,
                            color: Color(0xFF494552),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: TextFormField(
                      key: const Key('ec_phone_field'),
                      controller: _phoneController,
                      keyboardType: TextInputType.phone,
                      decoration: InputDecoration(
                        hintText: 'Mobile number',
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                          borderSide: const BorderSide(
                            color: Color(0xFF28006D),
                            width: 1.5,
                          ),
                        ),
                      ),
                      validator: (value) {
                        final res = _normalizePhoneInput(value ?? '');
                        if (!res.isValid) {
                          return res.errorMessage ?? 'Enter a valid mobile number.';
                        }
                        return null;
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),

              DropdownButtonFormField<String>(
                key: const Key('ec_relationship_field'),
                initialValue: _relationship,
                decoration: InputDecoration(
                  labelText: 'Relationship *',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                items: _relationships
                    .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                    .toList(),
                onChanged: _isSaving
                    ? null
                    : (value) {
                        if (value != null) {
                          setState(() => _relationship = value);
                        }
                      },
              ),
              const SizedBox(height: 8),

              SwitchListTile.adaptive(
                key: const Key('ec_primary_switch'),
                contentPadding: EdgeInsets.zero,
                value: _isPrimary,
                activeThumbColor: const Color(0xFF28006D),
                title: Text(
                  'Set as Primary Emergency Contact',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                onChanged: _isSaving
                    ? null
                    : (value) => setState(() => _isPrimary = value),
              ),
              const SizedBox(height: 16),

              Row(
                children: [
                  Expanded(
                    child: OutlinedButton(
                      onPressed:
                          _isSaving ? null : () => Navigator.of(context).pop(false),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: const Text('Cancel'),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: ElevatedButton(
                      key: const Key('ec_save_button'),
                      onPressed: _isSaving ? null : _save,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                      child: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Text('Save Contact'),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
