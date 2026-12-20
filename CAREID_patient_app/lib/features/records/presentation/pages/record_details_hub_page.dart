import 'dart:io';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/record_background_manager.dart';

/// Page 24: Record Details (Family Records Hub)
/// Figma node: 20:30521 (Framed as "Care ID - Family Records", screen title "Record Details")
/// Canvas: Careid patient app (x: 11094, y: 0, width: 390, height: 862)
///
/// Serves as the primary records landing page when tapping "Records" in the bottom navigation.
/// Offers access to:
/// 1. My Health Records (navigates to HealthRecordsLandingPage)
/// 2. Family Health Records
/// 3. Pet Records
class RecordDetailsHubPage extends StatefulWidget {
  const RecordDetailsHubPage({super.key});

  @override
  State<RecordDetailsHubPage> createState() => _RecordDetailsHubPageState();
}

class _RecordDetailsHubPageState extends State<RecordDetailsHubPage> {
  final ImagePicker _picker = ImagePicker();

  @override
  void initState() {
    super.initState();
    RecordBackgroundManager.instance.addListener(_onBackgroundsChanged);
    RecordBackgroundManager.instance.loadBackgroundsForCurrentPatient();
  }

  @override
  void dispose() {
    RecordBackgroundManager.instance.removeListener(_onBackgroundsChanged);
    super.dispose();
  }

  void _onBackgroundsChanged() {
    if (mounted) setState(() {});
  }

  Future<void> _showChangeImageSheet(String cardKey, String cardTitle) async {
    final hasCustom = RecordBackgroundManager.instance.hasCustomBackground(cardKey);
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Customize Background',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close_rounded, size: 22, color: Color(0xFF7A7583)),
                      onPressed: () => Navigator.of(ctx).pop(),
                    ),
                  ],
                ),
                Text(
                  'Select a photo for $cardTitle. Recommended size under 10MB.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF596173),
                  ),
                ),
                const SizedBox(height: 20),
                ListTile(
                  key: Key('change_image_gallery_$cardKey'),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: Color(0xFFF0EBF9),
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(Icons.photo_library_rounded, color: Color(0xFF28006D), size: 22),
                  ),
                  title: Text(
                    'Choose from Gallery',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      fontSize: 15,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  subtitle: Text(
                    'Pick an image from your device',
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF7A7583)),
                  ),
                  onTap: () {
                    Navigator.of(ctx).pop();
                    _pickCustomImage(cardKey, cardTitle);
                  },
                ),
                if (hasCustom) ...[
                  const Divider(height: 16),
                  ListTile(
                    key: Key('change_image_reset_$cardKey'),
                    leading: Container(
                      padding: const EdgeInsets.all(10),
                      decoration: const BoxDecoration(
                        color: Color(0xFFFFEBEE),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.restore_rounded, color: Color(0xFFBA1A1A), size: 22),
                    ),
                    title: Text(
                      'Reset to Default Image',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                        color: const Color(0xFFBA1A1A),
                      ),
                    ),
                    subtitle: Text(
                      'Revert back to original illustration',
                      style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF7A7583)),
                    ),
                    onTap: () {
                      Navigator.of(ctx).pop();
                      _resetCustomImage(cardKey, cardTitle);
                    },
                  ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _pickCustomImage(String cardKey, String cardTitle) async {
    try {
      final picked = await _picker.pickImage(
        source: ImageSource.gallery,
        imageQuality: 85,
        maxWidth: 1440,
      );
      if (picked == null) return;

      final file = File(picked.path);
      final bytes = await file.length();
      if (bytes > 10 * 1024 * 1024) {
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Selected image exceeds 10MB limit. Please choose a smaller file.',
              style: GoogleFonts.plusJakartaSans(fontSize: 13),
            ),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }

      await RecordBackgroundManager.instance.setCustomBackgroundFromFile(
        cardKey: cardKey,
        sourceFile: file,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Custom background updated for $cardTitle',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFF006971),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to update background: $e'),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
  }

  Future<void> _resetCustomImage(String cardKey, String cardTitle) async {
    try {
      await RecordBackgroundManager.instance.restoreDefaultBackground(cardKey);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Restored default background for $cardTitle',
            style: GoogleFonts.plusJakartaSans(fontSize: 13),
          ),
          backgroundColor: const Color(0xFF28006D),
          behavior: SnackBarBehavior.floating,
        ),
      );
    } catch (_) {}
  }

  void _navigateToMyHealthRecords() {
    Navigator.of(context).pushNamed(AppRoutes.healthRecordsLanding);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // Scrollable Content
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(
                top: 72, // Space for frosted Top App Bar
                bottom: 24,
                left: 16,
                right: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Card 1: My Health Records (Figma node 20:30533)
                  _buildRecordHubCard(
                    cardKey: 'my_health',
                    title: 'My Health Records',
                    description:
                        'Securely access and review synchronized medical, dental, and vision records for authorized Care ID account.',
                    bgImage: 'assets/images/family_records_my_health.png',
                    onContinue: _navigateToMyHealthRecords,
                  ),

                  const SizedBox(height: 16),

                  // Card 2: Family Management (Figma node 20:30556)
                  _buildRecordHubCard(
                    cardKey: 'family',
                    title: 'Family Management',
                    description:
                        'Securely access and review synchronized medical, dental, and vision records for authorized family members and dependents under your Care ID account.',
                    bgImage: 'assets/images/family_records_family.png',
                    onContinue: () {
                      Navigator.of(context).pushNamed(
                        AppRoutes.familyMemberList,
                        arguments: const {'originTabIndex': 1},
                      );
                    },
                  ),

                  const SizedBox(height: 16),

                  // Card 3: Pet Management (Figma node 20:30578)
                  _buildRecordHubCard(
                    cardKey: 'pets',
                    title: 'Pet Management',
                    description:
                        'Securely access and review synchronized vaccination history, exam notes, and prescriptions for your pet.',
                    bgImage: 'assets/images/family_records_pets.png',
                    isPet: true,
                    onContinue: () {
                      Navigator.of(context).pushNamed(AppRoutes.petRecords);
                    },
                  ),
                ],
              ),
            ),
          ),

          // Fixed Frosted Top App Bar (Figma node 20:30635)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),
        ],
      ),

      // Docked unified Bottom Navigation Bar (Tab 1: Records active)
      bottomNavigationBar: const CareIDBottomNavBar(
        currentIndex: 1,
      ),
    );
  }

  /// Top App Bar (Figma node 20:30635)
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
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Back button + Title
              Row(
                children: [
                  GestureDetector(
                    key: const Key('record_details_hub_back_button'),
                    onTap: () {
                      if (Navigator.of(context).canPop()) {
                        Navigator.of(context).pop();
                      } else {
                        Navigator.of(context).pushReplacementNamed(AppRoutes.home);
                      }
                    },
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 36,
                      height: 36,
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
                  Text(
                    'Record Details',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.2,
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

              // Right: Notification Bell + Profile Avatar
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CareIDNotificationButton(),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: () {
                      Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      padding: const EdgeInsets.all(2),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: Colors.white,
                        border: Border.all(
                          color: const Color(0xFF3F1D8B),
                          width: 2,
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1428006D),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipOval(
                        child: ListenableBuilder(
                          listenable: DemoPatientProfileStore.instance,
                          builder: (context, _) => CareIDAvatarImage(
                            avatarUrl: DemoPatientProfileStore
                                .instance
                                .currentProfile
                                .avatarAsset,
                            width: 36,
                            height: 36,
                            fit: BoxFit.cover,
                          ),
                        ),
                      ),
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

  /// Hub Card (Figma nodes 20:30533, 20:30556, 20:30578)
  Widget _buildRecordHubCard({
    required String cardKey,
    required String title,
    required String description,
    required String bgImage,
    required VoidCallback onContinue,
    bool isPet = false,
  }) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white,
            Color(0xFFF7FAFF),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1228006D),
            blurRadius: 24,
            offset: Offset(0, 10),
            spreadRadius: -8,
          ),
          BoxShadow(
            color: Color(0x08000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            // Background image: custom user image or default Figma-aligned illustrations
            if (RecordBackgroundManager.instance.hasCustomBackground(cardKey)) ...[
              Positioned.fill(
                child: Opacity(
                  opacity: 0.35,
                  child: Builder(
                    builder: (_) {
                      final bgPath =
                          RecordBackgroundManager.instance.getBackgroundPath(cardKey)!;
                      final bgVersion =
                          RecordBackgroundManager.instance.getBackgroundVersion(cardKey);
                      return Image.file(
                        File(bgPath),
                        key: ValueKey('${cardKey}_${bgPath}_$bgVersion'),
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => const SizedBox(),
                      );
                    },
                  ),
                ),
              ),
            ] else ...[
              // Exact Figma-aligned Background Graphics per Card
              if (title == 'My Health Records') ...[
                // Subtle Watermark Graphic at bottom right (Figma node 20:30534)
                Positioned(
                  right: -33,
                  bottom: -33,
                  width: 144,
                  height: 144,
                  child: Opacity(
                    opacity: 0.12,
                    child: SvgPicture.asset(
                      'assets/icons/record_vault_shield.svg',
                      colorFilter: const ColorFilter.mode(Color(0xFF56F5F8), BlendMode.srcIn),
                    ),
                  ),
                ),
                // Image 11 (Figma node 20:30536, left: -9, top: 13, size: 209)
                Positioned(
                  left: -9,
                  top: 13,
                  width: 209,
                  height: 209,
                  child: Opacity(
                    opacity: 0.25,
                    child: Image.asset(
                      bgImage,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const SizedBox(),
                    ),
                  ),
                ),
                // Image 12 (Figma node 20:30537, left: 154, top: 11, size: 209)
                Positioned(
                  left: 154,
                  top: 11,
                  width: 209,
                  height: 209,
                  child: Opacity(
                    opacity: 0.25,
                    child: Image.asset(
                      'assets/images/family_records_my_health_bg2.png',
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const SizedBox(),
                    ),
                  ),
                ),
              ] else if (title == 'Family Management') ...[
                // Image 10 (Figma node 20:30557, left: 61, top: 15, size: 225)
                Positioned(
                  left: 61,
                  top: 15,
                  width: 225,
                  height: 225,
                  child: Opacity(
                    opacity: 0.25,
                    child: Image.asset(
                      bgImage,
                      fit: BoxFit.contain,
                      errorBuilder: (context, error, stackTrace) => const SizedBox(),
                    ),
                  ),
                ),
                // Subtle Watermark Graphic at bottom right (Figma node 20:30558)
                Positioned(
                  right: -33,
                  bottom: -33,
                  width: 144,
                  height: 144,
                  child: Opacity(
                    opacity: 0.12,
                    child: SvgPicture.asset(
                      'assets/icons/record_vault_shield.svg',
                      colorFilter: const ColorFilter.mode(Color(0xFF56F5F8), BlendMode.srcIn),
                    ),
                  ),
                ),
              ] else if (isPet) ...[
                // Image 14 (Figma node 20:30579, left: -56, top: -1, width: 461, height: 263)
                Positioned(
                  left: -56,
                  top: -1,
                  width: 461,
                  height: 263,
                  child: Opacity(
                    opacity: 0.35,
                    child: Image.asset(
                      bgImage,
                      fit: BoxFit.cover,
                      errorBuilder: (context, error, stackTrace) => const SizedBox(),
                    ),
                  ),
                ),
              ],
            ],

            // Card Content
            Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Badges: Family Vault Active & HIPAA Compliant
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFF56F5F8).withValues(alpha: 0.40),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.lock_rounded,
                              size: 13,
                              color: Color(0xFF006E70),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              'CareID Health Vault',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF006E70),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            size: 15,
                            color: Color(0xFF00696B),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            'Encrypted Access',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF00696B),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),

                  const SizedBox(height: 14),

                  // Title
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 24,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                      letterSpacing: -0.3,
                      height: 1.25,
                    ),
                  ),

                  const SizedBox(height: 6),

                  // Description
                  Text(
                    description,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                      height: 1.5,
                    ),
                  ),

                  const SizedBox(height: 20),

                  // Bottom Action Row: Change Image + Continue Button
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // Change Image button
                      GestureDetector(
                        key: Key('record_hub_change_image_$cardKey'),
                        onTap: () => _showChangeImageSheet(cardKey, title),
                        behavior: HitTestBehavior.opaque,
                        child: Row(
                          children: [
                            Container(
                              width: 38,
                              height: 38,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: const Color(0xFFE7ECF6),
                                  width: 1,
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color(0x1228006D),
                                    blurRadius: 8,
                                    offset: Offset(0, 4),
                                  ),
                                ],
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.add_rounded,
                                  size: 18,
                                  color: Color(0xFF28006D),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              'Change image',
                              style: GoogleFonts.inter(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: const Color(0xFF596173),
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Continue CTA Button (Figma node 20:30552)
                      GestureDetector(
                        key: Key('record_hub_continue_${title.toLowerCase().replaceAll(' ', '_')}'),
                        onTap: onContinue,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 112,
                          height: 46,
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xFFA44CFF),
                                Color(0xFF5B14B8),
                              ],
                            ),
                            borderRadius: BorderRadius.circular(9999),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x4D5B14B8),
                                blurRadius: 9,
                                offset: Offset(0, 6),
                              ),
                            ],
                          ),
                          child: Center(
                            child: Text(
                              'Continue',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                                letterSpacing: 0.35,
                              ),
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
}

