import 'dart:async';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../../security/data/security_consent_service.dart';

/// Page 19: Manage Shared Access (Figma node 20:23597)
///
/// Complete security controls for shared health access:
/// - Frosted Top App Bar with back navigation, "Manage Access" title, user avatar
/// - Header Hero Banner: "Secure Sharing Hub" with deep violet gradient
/// - Section: Currently Shared (Active Doctor Consents from Backend)
/// - Section: Pending Requests (Pending Consents from Backend)
/// - Section: Recent Sessions
/// - Unified Frosted Bottom Navigation Bar
class ManageSharedAccessPage extends StatefulWidget {
  final int originTabIndex;

  const ManageSharedAccessPage({
    super.key,
    this.originTabIndex = 3,
  });

  @override
  State<ManageSharedAccessPage> createState() => _ManageSharedAccessPageState();
}

class _ManageSharedAccessPageState extends State<ManageSharedAccessPage> {
  List<Map<String, dynamic>> _activeConsents = [];
  List<Map<String, dynamic>> _pendingConsents = [];
  List<Map<String, dynamic>> _historyConsents = [];
  bool _isLoading = false;

  @override
  void initState() {
    super.initState();
    _loadConsents();
  }

  Future<void> _loadConsents() async {
    setState(() => _isLoading = true);
    final activeRes = await SecurityConsentService.instance.getActiveConsents();
    final allRes = await SecurityConsentService.instance.getConsents();
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (activeRes.isSuccess && activeRes.data != null) {
        _activeConsents = activeRes.data!;
      }
      if (allRes.isSuccess && allRes.data != null) {
        _pendingConsents = allRes.data!.where((c) => c['status'] == 'PENDING').toList();
        _historyConsents = allRes.data!.where((c) {
          final s = c['status']?.toString().toUpperCase();
          return s == 'WITHDRAWN' || s == 'REVOKED' || s == 'EXPIRED' || s == 'REJECTED';
        }).toList();
      }
    });
  }

  void _handleRevokeAccess(String consentId, String doctorOrPurpose) {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Revoke Access?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          'This doctor will immediately lose access to your medical history and clinical records ($doctorOrPurpose).',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(context).pop();
              final res = await SecurityConsentService.instance.withdrawConsent(consentId);
              if (!mounted) return;
              if (res.isSuccess) {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      'Access revoked successfully.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                    backgroundColor: const Color(0xFFBA1A1A),
                    behavior: SnackBarBehavior.floating,
                  ),
                );
                _loadConsents();
              } else {
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(
                      res.errorMessage ?? 'Failed to revoke access.',
                      style: GoogleFonts.plusJakartaSans(color: Colors.white),
                    ),
                    backgroundColor: const Color(0xFFBA1A1A),
                  ),
                );
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
            ),
            child: Text(
              'Revoke',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _handleApprovePending(String consentId) async {
    final res = await SecurityConsentService.instance.confirmConsent(consentId);
    if (!mounted) return;
    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Access request approved successfully.',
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
      _loadConsents();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            res.errorMessage ?? 'Failed to approve request.',
            style: GoogleFonts.plusJakartaSans(color: Colors.white),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  void _handleDeclinePending(String consentId) async {
    final res = await SecurityConsentService.instance.withdrawConsent(consentId);
    if (!mounted) return;
    if (res.isSuccess) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Access request declined.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: Colors.white,
            ),
          ),
          backgroundColor: const Color(0xFF494552),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
      _loadConsents();
    }
  }

  void _handleExtendSession(String sessionName) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Extended temporary access for $sessionName by 24h.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF5B14B8),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  Future<void> _openAddDoctorSheet() async {
    final searchController = TextEditingController();
    List<Map<String, dynamic>> doctors = [];
    bool loading = true;
    String? errorMsg;
    Timer? debounce;

    Future<void> runSearch(String q, StateSetter setModalState) async {
      setModalState(() {
        loading = true;
        errorMsg = null;
      });
      final effectiveQ = q.trim().isEmpty ? 'Dr.' : q.trim();
      final res = await SecurityConsentService.instance.searchVerifiedDoctors(effectiveQ);
      setModalState(() {
        loading = false;
        if (res.isSuccess && res.data != null) {
          final seenIds = <String>{};
          final uniqueVerified = <Map<String, dynamic>>[];
          for (final d in res.data!) {
            if ((d['verificationStatus']?.toString().toUpperCase() ?? '') != 'VERIFIED') {
              continue;
            }
            final id = d['id']?.toString().trim() ?? '';
            if (id.isNotEmpty && !seenIds.add(id)) {
              continue;
            }
            uniqueVerified.add(d);
          }
          doctors = uniqueVerified;
        } else {
          errorMsg = res.errorMessage ?? 'Failed to load verified doctors';
        }
      });
    }

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        bool initialized = false;
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            if (!initialized) {
              initialized = true;
              Future.microtask(() => runSearch('Dr.', setModalState));
            }
            final maxSheetHeight = MediaQuery.of(modalCtx).size.height * 0.78;
            return SafeArea(
              top: false,
              child: AnimatedPadding(
                duration: const Duration(milliseconds: 150),
                padding: EdgeInsets.only(
                  bottom: MediaQuery.of(modalCtx).viewInsets.bottom,
                ),
                child: ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: maxSheetHeight),
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(20, 14, 20, 16),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 40,
                            height: 4,
                            decoration: BoxDecoration(
                              color: const Color(0xFFE1E3E4),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'Add Verified Doctor',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                        const SizedBox(height: 10),
                        TextField(
                          controller: searchController,
                          textInputAction: TextInputAction.search,
                          decoration: InputDecoration(
                            hintText: 'Search by doctor name, specialty, or facility...',
                            prefixIcon: const Icon(Icons.search_rounded),
                            suffixIcon: searchController.text.isNotEmpty
                                ? IconButton(
                                    icon: const Icon(Icons.clear_rounded),
                                    onPressed: () {
                                      searchController.clear();
                                      runSearch('Dr.', setModalState);
                                    },
                                  )
                                : null,
                            border: OutlineInputBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                            contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                          ),
                          onChanged: (val) {
                            debounce?.cancel();
                            debounce = Timer(const Duration(milliseconds: 300), () {
                              runSearch(val, setModalState);
                            });
                          },
                          onSubmitted: (val) {
                            debounce?.cancel();
                            runSearch(val, setModalState);
                          },
                        ),
                        const SizedBox(height: 10),
                        Flexible(
                          child: loading
                              ? const Center(
                                  child: Padding(
                                    padding: EdgeInsets.all(24),
                                    child: CircularProgressIndicator(),
                                  ),
                                )
                              : errorMsg != null
                                  ? Center(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Text(errorMsg!, textAlign: TextAlign.center),
                                          const SizedBox(height: 10),
                                          ElevatedButton(
                                            onPressed: () => runSearch(searchController.text, setModalState),
                                            child: const Text('Retry'),
                                          ),
                                        ],
                                      ),
                                    )
                                  : doctors.isEmpty
                                      ? const Center(
                                          child: Padding(
                                            padding: EdgeInsets.all(24),
                                            child: Text('No verified doctors are currently available.'),
                                          ),
                                        )
                                      : ListView.separated(
                                          shrinkWrap: true,
                                          itemCount: doctors.length,
                                          separatorBuilder: (_, __) => const Divider(height: 1),
                                          itemBuilder: (_, i) {
                                            final doc = doctors[i];
                                            final name = doc['fullName']?.toString() ?? 'Doctor';
                                            final spec = doc['primarySpecialization']?.toString() ?? 'General Practice';
                                            final rawUser = doc['user'];
                                            final photoUrl = doc['profilePhotoUrl']?.toString() ??
                                                doc['avatarUrl']?.toString() ??
                                                doc['profile_photo_url']?.toString() ??
                                                (rawUser is Map
                                                    ? (rawUser['avatarUrl'] ?? rawUser['profilePhotoUrl'])?.toString()
                                                    : null);
                                            return Padding(
                                              padding: const EdgeInsets.symmetric(vertical: 8),
                                              child: Row(
                                                children: [
                                                  Container(
                                                    width: 40,
                                                    height: 40,
                                                    decoration: const BoxDecoration(
                                                      color: Color(0xFFE8DDFF),
                                                      shape: BoxShape.circle,
                                                    ),
                                                    child: ClipOval(
                                                      child: CareIDAvatarImage(
                                                        avatarUrl: photoUrl,
                                                        width: 40,
                                                        height: 40,
                                                        fit: BoxFit.cover,
                                                        placeholder: const Center(
                                                          child: Icon(
                                                            Icons.person,
                                                            size: 22,
                                                            color: Color(0xFF28006D),
                                                          ),
                                                        ),
                                                      ),
                                                    ),
                                                  ),
                                                  const SizedBox(width: 12),
                                                  Expanded(
                                                    child: Column(
                                                      crossAxisAlignment: CrossAxisAlignment.start,
                                                      children: [
                                                        Text(
                                                          name,
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(fontWeight: FontWeight.w600),
                                                        ),
                                                        Text(
                                                          '$spec • Verified',
                                                          maxLines: 1,
                                                          overflow: TextOverflow.ellipsis,
                                                          style: const TextStyle(
                                                            fontSize: 12,
                                                            color: Color(0xFF494552),
                                                          ),
                                                        ),
                                                      ],
                                                    ),
                                                  ),
                                                  const SizedBox(width: 8),
                                                  ElevatedButton(
                                                    onPressed: () {
                                                      debounce?.cancel();
                                                      Navigator.pop(ctx);
                                                      _showGrantConfirmationDialog(doc);
                                                    },
                                                    style: ElevatedButton.styleFrom(
                                                      backgroundColor: const Color(0xFF28006D),
                                                      foregroundColor: Colors.white,
                                                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                                                    ),
                                                    child: const Text('Select'),
                                                  ),
                                                ],
                                              ),
                                            );
                                          },
                                        ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
    debounce?.cancel();
  }

  Future<void> _showGrantConfirmationDialog(Map<String, dynamic> doc) async {
    final doctorId = doc['id']?.toString() ?? '';
    final doctorName = doc['fullName']?.toString() ?? 'Doctor';
    final specialty = doc['primarySpecialization']?.toString() ?? 'General Practice';
    int expiryDays = 90;
    bool submitting = false;

    await showDialog(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          backgroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text('Grant Medical Access'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Doctor: $doctorName', style: const TextStyle(fontWeight: FontWeight.w600)),
              Text('Specialty: $specialty'),
              const SizedBox(height: 10),
              const Text(
                'Scope: All Clinical Records (Medical Records, Prescriptions, Lab Reports, Imaging, Clinical Notes, Allergies & Documents).',
                style: TextStyle(fontSize: 12, color: Color(0xFF494552)),
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<int>(
                initialValue: expiryDays,
                decoration: const InputDecoration(
                  labelText: 'Access Duration',
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                ),
                items: const [
                  DropdownMenuItem(value: 30, child: Text('30 Days')),
                  DropdownMenuItem(value: 90, child: Text('90 Days')),
                  DropdownMenuItem(value: 365, child: Text('1 Year')),
                ],
                onChanged: (v) {
                  if (v != null) setDialogState(() => expiryDays = v);
                },
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: submitting ? null : () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              onPressed: submitting
                  ? null
                  : () async {
                      setDialogState(() => submitting = true);
                      final res = await SecurityConsentService.instance.grantDoctorAccess(
                        doctorId: doctorId,
                        accessScope: 'ALL',
                        expiresAt: DateTime.now().add(Duration(days: expiryDays)),
                      );
                      if (!mounted) return;
                      Navigator.pop(ctx);
                      if (res.isSuccess) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(content: Text('Access granted to $doctorName')),
                        );
                        _loadConsents();
                      } else {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res.errorMessage ?? 'Failed to grant access'),
                            backgroundColor: const Color(0xFFBA1A1A),
                          ),
                        );
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
              ),
              child: submitting
                  ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white))
                  : const Text('Grant Access'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      extendBody: true,
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          // 1. Scrollable Main Content
          Positioned.fill(
            child: SafeArea(
              bottom: false,
              child: SingleChildScrollView(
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
                        const SizedBox(height: 8),

                        // Section 1: Header Hero Banner
                        _buildHeaderHeroBanner(),

                        const SizedBox(height: 24),

                        // Dedicated Action Row: + Add Doctor
                        Align(
                          alignment: Alignment.centerRight,
                          child: ElevatedButton.icon(
                            onPressed: _openAddDoctorSheet,
                            icon: const Icon(Icons.add_rounded, size: 18),
                            label: Text(
                              'Add Doctor',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF28006D),
                              foregroundColor: Colors.white,
                              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(9999),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 16),

                        // Section 2: Currently Shared
                        _buildCurrentlySharedSection(),

                        const SizedBox(height: 24),

                        // Section 3: Pending Requests
                        _buildPendingRequestsSection(),

                        const SizedBox(height: 24),

                        // Section 4: Recent Sessions
                        _buildRecentSessionsSection(),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
          ),

          // 2. Fixed Top App Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),
        ],
      ),
      // 3. Persistent Unified Bottom Navigation Bar anchored to physical screen bottom
      bottomNavigationBar: CareIDBottomNavBar(
        currentIndex: widget.originTabIndex,
      ),
    );
  }

  /// Fixed Glassmorphic Top App Bar (Figma node 20:23628)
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
                color: Colors.white.withValues(alpha: 0.8),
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
              // Left Group: Back Arrow Button + Title
              Expanded(
                child: Row(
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
                  Expanded(
                    child: Text(
                      'Manage Access',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                        letterSpacing: -0.2,
                      ),
                    ),
                  ),
                ],
              ),
              ),

              const SizedBox(width: 8),
              // Right Group: Patient Avatar
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: const Color(0xFF3F1D8B),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: const Color(0xFF28006D).withValues(alpha: 0.10),
                    width: 2.0,
                  ),
                ),
                child: ClipOval(
                  child: ListenableBuilder(
                    listenable: DemoPatientProfileStore.instance,
                    builder: (context, _) => CareIDAvatarImage(
                      avatarUrl: DemoPatientProfileStore.instance.currentProfile.avatarAsset,
                      width: 40,
                      height: 40,
                      fit: BoxFit.cover,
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

  /// Section 1: Header Hero Banner (Figma node 20:23638)
  Widget _buildHeaderHeroBanner() {
    return Container(
      width: double.infinity,
      constraints: const BoxConstraints(minHeight: 192),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0828006D),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(20),
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xCC3F1D8B), // rgba(63, 29, 139, 0.80) 0%
              Color(0x003F1D8B), // rgba(63, 29, 139, 0.00) 100%
            ],
          ),
        ),
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(
              'Secure Sharing Hub',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 24,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                height: 32 / 24,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Control who sees your medical history with clinical precision and encryption-backed safety.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w400,
                color: Colors.white.withValues(alpha: 0.80),
                height: 24 / 16,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Section 2: CURRENTLY SHARED Section
  Widget _buildCurrentlySharedSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Section Header Row: "CURRENTLY SHARED" + count
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            Expanded(
              child: Text(
                'CURRENTLY SHARED',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                  letterSpacing: 0.7,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: const Color(0xFF28006D).withValues(alpha: 0.10),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                '${_activeConsents.length} Active',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                  height: 16 / 12,
                ),
              ),
            ),
          ],
        ),

        const SizedBox(height: 16),

        if (_isLoading)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 24),
            child: Center(child: CircularProgressIndicator(color: Color(0xFF28006D))),
          )
        else if (_activeConsents.isEmpty)
          Container(
            padding: const EdgeInsets.symmetric(vertical: 24),
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBC4D4)),
            ),
            child: Text(
              'No active doctor or provider access grants.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF6B7280),
              ),
            ),
          )
        else
          for (final consent in _activeConsents) ...[
            _buildActiveConsentCard(consent),
            const SizedBox(height: 12),
          ],
      ],
    );
  }

  Widget _buildActiveConsentCard(Map<String, dynamic> consent) {
    final consentId = consent['id']?.toString() ?? '';
    final purpose = consent['purpose']?.toString() ?? 'Clinical Consultation';
    final accessScope = consent['accessScope']?.toString() ?? 'ALL';
    final grantedAtRaw = consent['grantedAt']?.toString();
    String durationText = 'Active';
    if (grantedAtRaw != null) {
      final parsed = DateTime.tryParse(grantedAtRaw);
      if (parsed != null) {
        final diff = DateTime.now().difference(parsed);
        if (diff.inHours > 0) {
          durationText = 'Active for ${diff.inHours}h';
        } else {
          durationText = 'Active for ${diff.inMinutes}m';
        }
      }
    }

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: Container(
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.70),
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFFCBC4D4).withValues(alpha: 0.30),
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
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Avatar + Details & Live Status Badge
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 56,
                          height: 56,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD3E4FE),
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Center(
                            child: SvgPicture.asset(
                              'assets/icons/manage_stethoscope.svg',
                              width: 25,
                              height: 25,
                            ),
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (consent['doctor'] is Map &&
                                        (consent['doctor']['fullName']?.toString().trim().isNotEmpty ?? false))
                                    ? consent['doctor']['fullName'].toString()
                                    : (consent['purpose']?.toString() ?? 'Authorized Provider'),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0B1C30),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                purpose,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w400,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  // Live Status Pill
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFF75F2FE).withValues(alpha: 0.30),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          width: 8,
                          height: 8,
                          decoration: const BoxDecoration(
                            color: Color(0xFF006971),
                            shape: BoxShape.circle,
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Live',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF006971),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 16),

              // Middle Box: Full Access + Active duration
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/icons/manage_shield_access.svg',
                          width: 14,
                          height: 8,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '$accessScope Access',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                      ],
                    ),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          'assets/icons/manage_clock_duration.svg',
                          width: 11,
                          height: 13,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          durationText,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              const SizedBox(height: 16),

              // Revoke Access Action Button
              GestureDetector(
                onTap: () => _handleRevokeAccess(consentId, purpose),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(
                      color: const Color(0xFFBA1A1A).withValues(alpha: 0.20),
                      width: 2.0,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    'Revoke Access',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFBA1A1A),
                      letterSpacing: 0.28,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Section 3: PENDING REQUESTS Section
  Widget _buildPendingRequestsSection() {
    if (_pendingConsents.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'PENDING REQUESTS',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF494552),
            letterSpacing: 0.7,
          ),
        ),

        const SizedBox(height: 16),

        for (final pending in _pendingConsents) ...[
          _buildPendingConsentCard(pending),
          const SizedBox(height: 12),
        ],
      ],
    );
  }

  Widget _buildPendingConsentCard(Map<String, dynamic> pending) {
    final consentId = pending['id']?.toString() ?? '';
    final purpose = pending['purpose']?.toString() ?? 'Access Request';
    final type = pending['consentType']?.toString() ?? 'CLINICAL';

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 5, sigmaY: 5),
        child: Container(
          padding: const EdgeInsets.all(25),
          decoration: BoxDecoration(
            color: Colors.white.withValues(alpha: 0.70),
            borderRadius: BorderRadius.circular(20),
            border: const Border(
              left: BorderSide(color: Color(0xFF006971), width: 4.0),
              top: BorderSide(color: Color(0xFF006971), width: 1.0),
              right: BorderSide(color: Color(0xFF006971), width: 1.0),
              bottom: BorderSide(color: Color(0xFF006971), width: 1.0),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0A006971),
                blurRadius: 10,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Top Row: Circular Avatar + Details
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 64,
                    height: 64,
                    decoration: BoxDecoration(
                      color: const Color(0xFF006971).withValues(alpha: 0.10),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: const Color(0xFF006971).withValues(alpha: 0.20),
                        width: 2.0,
                      ),
                    ),
                    child: Center(
                      child: SvgPicture.asset(
                        'assets/icons/manage_lab_flask.svg',
                        width: 33,
                        height: 32,
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Dr. Marcus Vance, MD',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Requested: $purpose ($type)',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w400,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // Actions Row: Approve & Decline
              Row(
                children: [
                  // Approve Button (Solid Teal)
                  Expanded(
                    child: GestureDetector(
                      onTap: () => _handleApprovePending(consentId),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: const Color(0xFF006971),
                          borderRadius: BorderRadius.circular(12),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x33006971),
                              blurRadius: 6,
                              offset: Offset(0, 2),
                            ),
                          ],
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          'Approve',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                            letterSpacing: 0.28,
                          ),
                        ),
                      ),
                    ),
                  ),

                  const SizedBox(width: 8),

                  // Decline Button (Soft Blue)
                  GestureDetector(
                    onTap: () => _handleDeclinePending(consentId),
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: const Color(0xFFD3E4FE).withValues(alpha: 0.50),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        'Decline',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF494552),
                          letterSpacing: 0.28,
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

  /// Section 4: RECENT SESSIONS Section
  Widget _buildRecentSessionsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'RECENT SESSIONS',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF494552),
            letterSpacing: 0.7,
          ),
        ),

        const SizedBox(height: 16),

        if (_historyConsents.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.30),
                width: 1.0,
              ),
            ),
            child: Center(
              child: Text(
                'No recent access history.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF79747E),
                ),
              ),
            ),
          )
        else
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.30),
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
            child: Column(
              children: [
                for (int i = 0; i < _historyConsents.length; i++)
                  _buildRealSessionItem(
                    consent: _historyConsents[i],
                    hasBorderTop: i > 0,
                  ),
              ],
            ),
          ),
      ],
    );
  }

  /// Single Session Item inside the Recent Sessions container from backend
  Widget _buildRealSessionItem({
    required Map<String, dynamic> consent,
    required bool hasBorderTop,
  }) {
    final doctorName = consent['doctorName'] ?? consent['doctor']?['name'] ?? consent['doctorProfile']?['name'] ?? 'Healthcare Provider';
    final status = consent['status']?.toString().toUpperCase() ?? 'EXPIRED';
    final purpose = consent['purpose'] ?? consent['scope'] ?? 'Medical Records';
    final subtitle = '$status • $purpose';

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        border: hasBorderTop
            ? Border(
                top: BorderSide(
                  color: const Color(0xFFCBC4D4).withValues(alpha: 0.15),
                  width: 1.0,
                ),
              )
            : null,
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: const Color(0xFFE5EEFF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(
              child: SvgPicture.asset(
                'assets/icons/manage_doc_icon.svg',
                width: 18,
                height: 18,
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  doctorName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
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
          ),
        ],
      ),
    );
  }

  /// Single Session Item inside the Recent Sessions container
  Widget _buildSessionItem({
    required String title,
    required String subtitle,
    required bool hasBorderTop,
  }) {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        border: hasBorderTop
            ? Border(
                top: BorderSide(
                  color: const Color(0xFFCBC4D4).withValues(alpha: 0.15),
                  width: 1.0,
                ),
              )
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Icon + Title & Subtitle
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5EEFF),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Center(
                    child: SvgPicture.asset(
                      'assets/icons/manage_doc_icon.svg',
                      width: 18,
                      height: 18,
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF0B1C30),
                          height: 24 / 16,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF494552),
                          height: 20 / 14,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Right: "Extend" Action Button
          GestureDetector(
            onTap: () => _handleExtendSession(title),
            behavior: HitTestBehavior.opaque,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  SvgPicture.asset(
                    'assets/icons/manage_extend_arrow.svg',
                    width: 10,
                    height: 10,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Extend',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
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
  }
}
