import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../localization/app_locale_manager.dart';
import '../routing/app_routes.dart';
import '../utils/document_picker_helper.dart';
import '../utils/document_capture_session_manager.dart';

/// Unified CareID Frosted Bottom Navigation Bar with interactive center QR FAB
/// and animated Scan Health Record / Scan Insurance option bubbles.
class CareIDBottomNavBar extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int>? onTabSelected;

  const CareIDBottomNavBar({
    super.key,
    this.currentIndex = 0,
    this.onTabSelected,
  });

  @override
  State<CareIDBottomNavBar> createState() => _CareIDBottomNavBarState();
}

class _CareIDBottomNavBarState extends State<CareIDBottomNavBar>
    with SingleTickerProviderStateMixin {
  bool _isMenuOpen = false;
  late AnimationController _animController;
  late Animation<double> _expandAnimation;

  @override
  void initState() {
    super.initState();
    _animController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 250),
    );
    _expandAnimation = CurvedAnimation(
      parent: _animController,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeIn,
    );
  }

  @override
  void dispose() {
    _animController.dispose();
    super.dispose();
  }

  void _toggleMenu() {
    setState(() {
      _isMenuOpen = !_isMenuOpen;
      if (_isMenuOpen) {
        _animController.forward();
      } else {
        _animController.reverse();
      }
    });
  }

  void _closeMenu() {
    if (_isMenuOpen) {
      setState(() {
        _isMenuOpen = false;
        _animController.reverse();
      });
    }
  }

  Future<void> _onScanHealthRecordTapped() async {
    _closeMenu();
    final result = await DocumentPickerHelper.instance.captureFromCamera(
      maxSizeBytes: DocumentPickerHelper.maxMedicalFileSizeBytes,
    );
    if (!mounted) return;
    if (result.isCancelled) return;
    if (result.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.errorMessage!),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    if (result.document != null) {
      final doc = result.document!;
      Navigator.of(context).pushNamed(
        AppRoutes.uploadMedicalRecord,
        arguments: {
          'fileBytes': doc.bytes,
          'filename': doc.name,
          'mimeType': doc.mimeType,
          'category': 'GENERAL_MEDICAL',
        },
      );
    }
  }

  Future<void> _onScanInsuranceTapped() async {
    _closeMenu();
    if (!mounted) return;
    await DocumentCaptureSessionManager.instance.savePendingSession(
      category: 'INSURANCE_CARD',
    );
    final result = await DocumentPickerHelper.instance.captureFromCamera(
      maxSizeBytes: DocumentPickerHelper.maxInsuranceFileSizeBytes,
    );
    if (!mounted) return;
    if (result.isCancelled) {
      await DocumentCaptureSessionManager.instance.clearSession();
      return;
    }
    if (result.errorMessage != null) {
      await DocumentCaptureSessionManager.instance.clearSession();
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(result.errorMessage!),
          backgroundColor: Colors.red.shade700,
        ),
      );
      return;
    }
    if (result.document != null) {
      final doc = result.document!;
      await DocumentCaptureSessionManager.instance.savePendingSession(
        category: 'INSURANCE_CARD',
        imageBytes: doc.bytes,
      );
      Navigator.of(context).pushNamed(
        AppRoutes.capturedDocumentPreview,
        arguments: {
          'imageBytes': doc.bytes,
          'filename': doc.name,
          'mimeType': doc.mimeType,
          'category': 'INSURANCE_CARD',
          'isDirectScan': true,
        },
      );
    }
  }

  void _handleTabTap(int index) {
    _closeMenu();
    widget.onTabSelected?.call(index);

    // Default route handling
    if (index == 0) {
      if (widget.currentIndex == 0) return;
      final currentRoute = ModalRoute.of(context)?.settings.name;
      if (currentRoute != AppRoutes.home) {
        if (Navigator.of(context).canPop()) {
          Navigator.of(context).popUntil((route) => route.settings.name == AppRoutes.home || route.isFirst);
        } else {
          Navigator.of(context).pushReplacementNamed(AppRoutes.home);
        }
      }
    } else if (index == 1) {
      if (widget.currentIndex == 1) {
        final currentRoute = ModalRoute.of(context)?.settings.name;
        if (currentRoute == AppRoutes.recordDetailsHub) return;
        Navigator.of(context).popUntil((route) => route.settings.name == AppRoutes.recordDetailsHub || route.isFirst);
        return;
      }
      final currentRoute = ModalRoute.of(context)?.settings.name;
      if (currentRoute != AppRoutes.recordDetailsHub) {
        Navigator.of(context).pushNamed(AppRoutes.recordDetailsHub);
      }
    } else if (index == 2) {
      if (widget.currentIndex == 2) {
        final currentRoute = ModalRoute.of(context)?.settings.name;
        if (currentRoute == AppRoutes.doctors) return;
        Navigator.of(context).popUntil((route) => route.settings.name == AppRoutes.doctors || route.isFirst);
        return;
      }
      final currentRoute = ModalRoute.of(context)?.settings.name;
      if (currentRoute != AppRoutes.doctors) {
        Navigator.of(context).pushNamed(AppRoutes.doctors);
      }
    } else if (index == 3) {
      if (widget.currentIndex == 3) {
        final currentRoute = ModalRoute.of(context)?.settings.name;
        if (currentRoute == AppRoutes.profileSettingsHub) return;
        Navigator.of(context).popUntil((route) => route.settings.name == AppRoutes.profileSettingsHub || route.isFirst);
        return;
      }
      final currentRoute = ModalRoute.of(context)?.settings.name;
      if (currentRoute != AppRoutes.profileSettingsHub) {
        Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 360;
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final textScale = MediaQuery.textScalerOf(context).scale(1.0).clamp(1.0, 1.8);
    final barContentHeight = 78.0 + (textScale - 1.0) * 18.0;
    final totalBarHeight = barContentHeight + bottomInset;
    final fabSize = isCompact ? 60.0 : 62.0;
    const fabOverhang = 16.0;
    final outerHeight = totalBarHeight + fabOverhang;
    final centerGap = fabSize + (isCompact ? 8.0 : 14.0);
    final horizontalPad = isCompact ? 4.0 : 8.0;

    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      height: _isMenuOpen ? outerHeight + 86.0 : outerHeight,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          // 1. Frosted Glass Navigation Bar Container & Base Layer
          Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            height: outerHeight,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.bottomCenter,
              children: [
                ClipRect(
                  child: BackdropFilter(
                    filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                    child: Container(
                      height: totalBarHeight,
                      padding: EdgeInsets.only(
                        left: horizontalPad,
                        right: horizontalPad,
                        bottom: bottomInset,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.92),
                        border: Border(
                          top: BorderSide(
                            color: const Color(0xFFE7ECF6).withValues(alpha: 0.90),
                            width: 1.0,
                          ),
                        ),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x0F3F1D8B),
                            blurRadius: 24,
                            offset: Offset(0, -8),
                          ),
                        ],
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Tab 0: Home
                          Expanded(
                            child: _buildNavItem(
                              label: context.tr('nav_home'),
                              iconPath: 'assets/icons/nav_home_clean.svg',
                              isActive: widget.currentIndex == 0,
                              isCompact: isCompact,
                              onTap: () => _handleTabTap(0),
                            ),
                          ),

                          // Tab 1: Records
                          Expanded(
                            child: _buildNavItem(
                              label: context.tr('nav_records'),
                              iconPath: 'assets/icons/nav_records_clean.svg',
                              isActive: widget.currentIndex == 1,
                              isCompact: isCompact,
                              onTap: () => _handleTabTap(1),
                            ),
                          ),

                          // Central gap for Elevated FAB
                          SizedBox(width: centerGap),

                          // Tab 2: Doctor / Family
                          Expanded(
                            child: _buildNavItem(
                              label: context.tr('nav_doctors'),
                              iconPath: 'assets/icons/nav_doctor_clean.svg',
                              isActive: widget.currentIndex == 2,
                              isCompact: isCompact,
                              onTap: () => _handleTabTap(2),
                            ),
                          ),

                          // Tab 3: Profile
                          Expanded(
                            child: _buildNavItem(
                              label: context.tr('nav_profile'),
                              iconPath: 'assets/icons/nav_profile_clean.svg',
                              isActive: widget.currentIndex == 3,
                              isCompact: isCompact,
                              onTap: () => _handleTabTap(3),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),

                // Central Elevated Floating Action Button (60-62 dp)
                Positioned(
                  top: 0,
                  child: Semantics(
                    button: true,
                    label: 'Scan record or insurance card',
                    child: GestureDetector(
                      onTap: _toggleMenu,
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 200),
                        width: fabSize,
                        height: fabSize,
                        decoration: BoxDecoration(
                          color: _isMenuOpen ? const Color(0xFF3F1D8B) : const Color(0xFF5B14B8),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3.5),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF5B14B8).withValues(alpha: _isMenuOpen ? 0.60 : 0.40),
                              blurRadius: _isMenuOpen ? 20 : 16,
                              offset: const Offset(0, 6),
                            ),
                          ],
                        ),
                        child: Center(
                          child: AnimatedRotation(
                            turns: _isMenuOpen ? 0.125 : 0.0,
                            duration: const Duration(milliseconds: 200),
                            child: SvgPicture.asset(
                              'assets/icons/nav_qr_scan.svg',
                              width: 24,
                              height: 24,
                              colorFilter: const ColorFilter.mode(Colors.white, BlendMode.srcIn),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // 2. Dismiss Backdrop (only active and interactive when open)
          if (_isMenuOpen)
            Positioned.fill(
              bottom: totalBarHeight,
              child: GestureDetector(
                onTap: _closeMenu,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  color: Colors.transparent,
                ),
              ),
            ),

          // 3. Option Bubbles Layer (PAINTED ON TOP OF NAVIGATION BAR)
          Positioned(
            bottom: totalBarHeight + 18,
            child: ScaleTransition(
              scale: _expandAnimation,
              alignment: Alignment.bottomCenter,
              child: FadeTransition(
                opacity: _expandAnimation,
                child: IgnorePointer(
                  ignoring: !_isMenuOpen,
                  child: ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: (MediaQuery.sizeOf(context).width - 16).clamp(240.0, 600.0),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          // Option Bubble 1: Scan Health Record
                          _buildOptionBubble(
                            title: context.tr('upload_record'),
                            icon: Icons.document_scanner_rounded,
                            iconColor: const Color(0xFF006D76),
                            backgroundColor: Colors.white,
                            textColor: const Color(0xFF0B1C30),
                            onTap: _onScanHealthRecordTapped,
                          ),

                          const SizedBox(width: 10),

                          // Option Bubble 2: Scan Insurance
                          _buildOptionBubble(
                            title: context.tr('scan_insurance'),
                            icon: Icons.credit_card_rounded,
                            iconColor: Colors.white,
                            backgroundColor: const Color(0xFF5B14B8),
                            textColor: Colors.white,
                            onTap: _onScanInsuranceTapped,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Option Bubble above FAB
  Widget _buildOptionBubble({
    required String title,
    required IconData icon,
    required Color iconColor,
    required Color backgroundColor,
    required Color textColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 14),
        decoration: BoxDecoration(
          color: backgroundColor,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.6)),
          boxShadow: const [
            BoxShadow(
              color: Color(0x263F1D8B),
              blurRadius: 16,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Icon(icon, size: 20, color: iconColor),
            const SizedBox(width: 8),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: textColor,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Single Tab Navigation Destination
  Widget _buildNavItem({
    required String label,
    required String iconPath,
    required bool isActive,
    required bool isCompact,
    required VoidCallback onTap,
  }) {
    final iconSize = isCompact ? 26.0 : 27.0;
    final pillWidth = isCompact ? 50.0 : 58.0;
    final labelFontSize = isCompact ? 12.0 : 13.0;

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Container(
                width: pillWidth,
                height: 36,
                decoration: BoxDecoration(
                  color: isActive ? const Color(0xCC75F2FE) : Colors.transparent,
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Center(
                  child: SvgPicture.asset(
                    iconPath,
                    width: iconSize,
                    height: iconSize,
                    colorFilter: ColorFilter.mode(
                      isActive ? const Color(0xFF002022) : const Color(0xFF494552),
                      BlendMode.srcIn,
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: labelFontSize,
                    height: 1.15,
                    fontWeight: isActive ? FontWeight.w700 : FontWeight.w600,
                    color: isActive ? const Color(0xFF28006D) : const Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
