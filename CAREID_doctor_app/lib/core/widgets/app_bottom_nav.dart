import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../routes/app_routes.dart';
import '../services/session_service.dart';

/// AppBottomNav — Centralized, Figma-standardized floating bottom navigation shell
/// (CAREID-AIO-FIGMA: Node 10:325, 10:1105, 10:1512, 10:3209)
class AppBottomNav extends StatefulWidget {
  final int currentIndex;
  final ValueChanged<int>? onTap;
  final bool? isVeterinarian;

  const AppBottomNav({
    super.key,
    required this.currentIndex,
    this.onTap,
    this.isVeterinarian,
  });

  @override
  State<AppBottomNav> createState() => _AppBottomNavState();
}

class _AppBottomNavState extends State<AppBottomNav> {
  bool _isVeterinarian = false;

  @override
  void initState() {
    super.initState();
    if (widget.isVeterinarian != null) {
      _isVeterinarian = widget.isVeterinarian!;
    } else {
      _resolveRole();
    }
  }

  Future<void> _resolveRole() async {
    final isVet = await SessionService().isVeterinarianSession();
    if (mounted && isVet != _isVeterinarian) {
      setState(() {
        _isVeterinarian = isVet;
      });
    }
  }

  bool get _effectiveIsVet => widget.isVeterinarian ?? _isVeterinarian;

  void _handleTap(BuildContext context, int index) {
    if (widget.onTap != null) {
      widget.onTap!(index);
      return;
    }

    if (index == widget.currentIndex) return;

    switch (index) {
      case 0:
        Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
        break;
      case 1:
        Navigator.pushReplacementNamed(
          context,
          _effectiveIsVet ? AppRoutes.petRecords : AppRoutes.patientDirectory,
        );
        break;
      case 2:
        Navigator.pushReplacementNamed(context, AppRoutes.appointmentsOverview);
        break;
      case 3:
        Navigator.pushReplacementNamed(context, AppRoutes.doctorProfile);
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final isCompact = screenWidth < 360;
    final viewBottom = MediaQuery.viewPaddingOf(context).bottom;
    final paddingBottom = MediaQuery.paddingOf(context).bottom;
    final bottomInset = viewBottom > 0 ? viewBottom : paddingBottom;
    final double bottomSpacing = bottomInset > 0 ? bottomInset + 8 : 20.0;
    final double navMarginH = isCompact ? 12.0 : 18.0;
    final double navHeight = isCompact ? 78.0 : 82.0;
    final double centerButtonSize = isCompact ? 60.0 : 64.0;
    final double centerSpacer = isCompact ? 62.0 : 70.0;

    return Center(
      heightFactor: 1.0,
      child: Container(
        constraints: const BoxConstraints(maxWidth: 460),
        margin: EdgeInsets.fromLTRB(navMarginH, 0, navMarginH, bottomSpacing),
        height: navHeight,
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
              blurRadius: 25,
              offset: Offset(0, 20),
              spreadRadius: -5,
            ),
            BoxShadow(
              color: Color(0x1A000000),
              blurRadius: 10,
              offset: Offset(0, 8),
              spreadRadius: -6,
            ),
          ],
        ),
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.center,
          children: [
            Row(
              children: [
                // 0: Home (Node 10:325)
                Expanded(
                  child: _buildNavItem(
                    context: context,
                    index: 0,
                    activeIcon: Icons.grid_view_rounded,
                    inactiveIcon: Icons.grid_view_rounded,
                    label: 'Home',
                  ),
                ),

                // 1: Patients / Pet Patients (Node 10:330)
                Expanded(
                  child: _buildNavItem(
                    context: context,
                    index: 1,
                    activeIcon: _effectiveIsVet
                        ? Icons.pets_rounded
                        : Icons.people_alt_rounded,
                    inactiveIcon: _effectiveIsVet
                        ? Icons.pets_outlined
                        : Icons.people_outline_rounded,
                    label: _effectiveIsVet ? 'Pet Patients' : 'Patients',
                  ),
                ),

                // Center Spacer for floating elevated Scan QR button
                SizedBox(width: centerSpacer),

                // 2: Schedule / Pet Visits (Node 10:335)
                Expanded(
                  child: _buildNavItem(
                    context: context,
                    index: 2,
                    activeIcon: Icons.calendar_today_rounded,
                    inactiveIcon: Icons.calendar_today_outlined,
                    label: _effectiveIsVet ? 'Pet Visits' : 'Schedule',
                  ),
                ),

                // 3: Profile (Node 10:340)
                Expanded(
                  child: _buildNavItem(
                    context: context,
                    index: 3,
                    activeIcon: Icons.person_rounded,
                    inactiveIcon: Icons.person_outline_rounded,
                    label: 'Profile',
                  ),
                ),
              ],
            ),

            // Elevated Center Scan QR Button (Figma Node 10:345)
            Positioned(
              top: -22,
              child: Semantics(
                button: true,
                label: 'Scan QR Code',
                child: GestureDetector(
                  onTap: () async {
                    const channel = MethodChannel('com.careid.doctor/permissions');
                    String status = 'denied';
                    try {
                      status = await channel.invokeMethod<String>('checkCameraPermission') ?? 'denied';
                    } catch (_) {}
                    if (!context.mounted) return;
                    if (status == 'granted') {
                      Navigator.pushNamed(context, AppRoutes.liveQrScanner);
                    } else {
                      Navigator.pushNamed(context, AppRoutes.cameraPermission);
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: centerButtonSize,
                    height: centerButtonSize,
                    decoration: BoxDecoration(
                      color: const Color(0xFF5B14B8),
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFF8F9FF), width: 4),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x40000000), // rgba(0,0,0,0.25)
                          blurRadius: 25,
                          offset: Offset(0, 12),
                        ),
                      ],
                    ),
                    child: const Center(
                      child: Icon(
                        Icons.qr_code_scanner_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildNavItem({
    required BuildContext context,
    required int index,
    required IconData activeIcon,
    required IconData inactiveIcon,
    required String label,
  }) {
    final bool isSelected = widget.currentIndex == index;
    final bool isCompact = MediaQuery.sizeOf(context).width < 360;
    final double iconSize = isCompact ? 24.0 : 26.0;
    final double labelFontSize = isCompact ? 11.5 : 12.0;

    return Semantics(
      button: true,
      selected: isSelected,
      label: label,
      child: InkWell(
        onTap: () => _handleTap(context, index),
        borderRadius: BorderRadius.circular(9999),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
          child: Container(
            padding: EdgeInsets.symmetric(
              horizontal: isCompact ? 6 : 10,
              vertical: 6,
            ),
            decoration: isSelected
                ? BoxDecoration(
                    color: const Color(0xFF76F1FF),
                    borderRadius: BorderRadius.circular(9999),
                  )
                : null,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  isSelected ? activeIcon : inactiveIcon,
                  size: iconSize,
                  color: isSelected
                      ? const Color(0xFF006D76)
                      : const Color(0xFF494552),
                ),
                const SizedBox(height: 2),
                SizedBox(
                  width: double.infinity,
                  child: Text(
                    label,
                    textAlign: TextAlign.center,
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                    textScaler: MediaQuery.textScalerOf(context).clamp(
                      minScaleFactor: 1.0,
                      maxScaleFactor: 1.25,
                    ),
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: labelFontSize,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isSelected
                          ? const Color(0xFF006D76)
                          : const Color(0xFF494552),
                      height: 1.2,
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
}
