import 'dart:io';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';

/// Professional Credentials Screen — Pixel-perfect reproduction of Figma node 10:8170
/// (CAREID-AIO-FIGMA)
///
/// Single source of truth for visual design: Figma node 10:8170
/// Single source of truth for business logic/data: CAREiD Doctor codebase
class ProfessionalCredentialsScreen extends StatefulWidget {
  final String? deaLicense;
  final String? educationCredits;
  final String? certifications;
  final String? npdbStatus;
  final String? npiNumber;
  final String? einNumber;
  final String? lastSyncTime;

  const ProfessionalCredentialsScreen({
    super.key,
    this.deaLicense,
    this.educationCredits,
    this.certifications,
    this.npdbStatus,
    this.npiNumber,
    this.einNumber,
    this.lastSyncTime,
  });

  @override
  State<ProfessionalCredentialsScreen> createState() =>
      _ProfessionalCredentialsScreenState();
}

class _ProfessionalCredentialsScreenState
    extends State<ProfessionalCredentialsScreen> {
  static const MethodChannel _filePickerChannel = MethodChannel(
    'com.careid.doctor/file_picker',
  );

  String? _doctorId;
  String? _liveLicense;
  String? _liveCouncil;
  String? _liveCertifications;
  String? _liveProviderId;
  String? _liveVerificationStatus;
  String? _liveVerificationNotes;
  String? _liveFacilityName;
  String? _liveCreatedAt;
  List<DoctorDocumentItem> _documents = [];
  bool _isUploading = false;

  @override
  void initState() {
    super.initState();
    _loadLiveCredentials();
  }

  Future<void> _loadLiveCredentials() async {
    try {
      final profile = await DoctorService().getMyProfile();
      List<DoctorDocumentItem> docs = [];
      try {
        docs = await DoctorService().getDocuments(profile.id);
      } catch (_) {}
      if (!mounted) return;
      final reg = profile.registrationNumber ?? profile.licenseNumber;
      final certTitles = profile.certifications
          .map((c) => c['title']?.toString().trim() ?? '')
          .where((t) => t.isNotEmpty)
          .toList();
      setState(() {
        _doctorId = profile.id;
        _liveLicense = (reg != null && reg.isNotEmpty) ? reg : null;
        _liveCouncil = profile.medicalCouncil;
        _liveCertifications = certTitles.isNotEmpty ? certTitles.join(', ') : null;
        _liveProviderId = profile.providerIdentifier;
        _liveVerificationStatus = profile.verificationStatus;
        _liveVerificationNotes = profile.verificationNotes;
        _liveFacilityName = profile.primaryFacilityName;
        _liveCreatedAt = profile.createdAt;
        _documents = docs;
      });
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final args =
        ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?;

    final deaLicense =
        _liveLicense ??
        widget.deaLicense ??
        args?['deaLicense'] as String? ??
        'Not provided';
    final educationCredits =
        widget.educationCredits ??
        args?['educationCredits'] as String? ??
        (_liveCouncil != null && _liveCouncil!.isNotEmpty ? _liveCouncil! : 'Not provided');
    final certifications =
        widget.certifications ??
        args?['certifications'] as String? ??
        (_liveCertifications ?? 'None recorded');
    final hasPendingUpdate = (_liveVerificationNotes ?? '').contains('[PENDING CREDENTIAL UPDATE]');
    final npdbStatus =
        widget.npdbStatus ??
        args?['npdbStatus'] as String? ??
        (hasPendingUpdate
            ? '${_liveVerificationStatus ?? 'VERIFIED'} (Update Pending)'
            : (_liveVerificationStatus != null && _liveVerificationStatus!.isNotEmpty
                ? _liveVerificationStatus!
                : 'Not verified'));
    final npiNumber =
        widget.npiNumber ??
        args?['npiNumber'] as String? ??
        (_liveProviderId != null && _liveProviderId!.isNotEmpty
            ? _liveProviderId!
            : 'Not provided');
    final einNumber =
        widget.einNumber ??
        args?['einNumber'] as String? ??
        (_liveFacilityName != null && _liveFacilityName!.isNotEmpty
            ? _liveFacilityName!
            : 'Not provided');
    final lastSyncTime =
        widget.lastSyncTime ??
        args?['lastSyncTime'] as String? ??
        (_liveCreatedAt != null && _liveCreatedAt!.length >= 10
            ? 'Synced: ${_liveCreatedAt!.substring(0, 10)}'
            : 'Status: ${_liveVerificationStatus ?? 'Unverified'}');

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
              // 1. Header - TopAppBar (Node 10:8213)
              _buildTopAppBar(context),

              // 2. Scrollable Body
              Expanded(
                child: RefreshIndicator(
                  color: const Color(0xFF28006D),
                  onRefresh: _loadLiveCredentials,
                  child: SingleChildScrollView(
                    physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 24,
                    vertical: 24,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header Section: Title & Subtitle (Node 10:8224)
                      _buildHeaderSection(),
                      const SizedBox(height: 24),

                      // 2x3 Bento Grid of Credential Cards (Node 10:8233)
                      _buildCredentialsGrid(
                        deaLicense: deaLicense,
                        educationCredits: educationCredits,
                        certifications: certifications,
                        npdbStatus: npdbStatus,
                        npiNumber: npiNumber,
                        einNumber: einNumber,
                      ),
                      const SizedBox(height: 24),

                      // Card: Identity Verification (Node 10:8288)
                      _buildIdentityVerificationCard(),
                      const SizedBox(height: 20),

                      // Submitted Credential Documents
                      _buildSubmittedDocumentsSection(),
                      const SizedBox(height: 20),

                      // Footer Verification Status & Sync (Node 10:8309)
                      _buildFooterStatus(lastSyncTime),
                      const SizedBox(height: 24),

                      // Floating Update Credentials Action Pill Bar (Node 10:8200)
                      _buildUpdateCredentialsBar(context),

                      // Spacing for floating bottom navigation shell
                      const SizedBox(height: 100),
                    ],
                  ),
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
  // 1. Header - TopAppBar (Figma Node 10:8213, 10:8214)
  // Height: 64px, Background: #F3F4F5, Shadow: 0 1px 1px rgba(0,0,0,0.05)
  // ==========================================
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Color(0xFFF3F4F5),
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
          // Left: Go Back Button (Node 10:8216, 10:8217)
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

          // Center: CareID Logo (Node 10:8220)
          GestureDetector(
            onTap: () {
              Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
            },
            behavior: HitTestBehavior.opaque,
            child: Image.asset(
              'assets/images/careid_appbar_clean.png',
              width: 98,
              height: 22.05,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => const Text(
                'CareID',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF28006D),
                ),
              ),
            ),
          ),

          // Right: Doctor Profile Avatar (Node 10:8221, 10:8222)
          Container(
            width: 40,
            height: 40,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFFE7E8E9), width: 2),
            ),
            child: const DoctorAvatarWidget(size: 36),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Header Section: Title & Subtitle (Figma Node 10:8224)
  // Icon in rgba(40,0,109,0.1) container + Title 20px bold + Subtitle 14px
  // ==========================================
  Widget _buildHeaderSection() {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Left Icon Box (Node 10:8225, 10:8226)
        Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            color: const Color(0x1A28006D), // rgba(40,0,109,0.1)
            borderRadius: BorderRadius.circular(12),
          ),
          child: const Center(
            child: Icon(
              Icons.badge_outlined,
              size: 20,
              color: Color(0xFF28006D),
            ),
          ),
        ),
        const SizedBox(width: 12),

        // Title and Subtitle (Node 10:8228)
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: const [
              Text(
                'Professional Credentials',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: Color(0xFF191C1D),
                  height: 1.4,
                ),
              ),
              SizedBox(height: 2),
              Text(
                'Review your active medical licenses and IDs',
                style: TextStyle(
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
      ],
    );
  }

  // ==========================================
  // 2x3 Bento Grid of Credential Cards (Figma Node 10:8233)
  // Row 1: DEA License (Blue) | Education Credit (Emerald)
  // Row 2: Certifications (Orange) | NPDB: Letters (Purple)
  // Row 3: Personal NPI (Rose) | EIN Number (Cyan)
  // ==========================================
  Widget _buildCredentialsGrid({
    required String deaLicense,
    required String educationCredits,
    required String certifications,
    required String npdbStatus,
    required String npiNumber,
    required String einNumber,
  }) {
    final combinedJurisdiction = '${_liveCouncil ?? ''} ${_liveLicense ?? ''} ${_liveProviderId ?? ''}'.toUpperCase();
    final isUsJurisdiction = RegExp(r'\b(US|USA|DEA|NPI|AMA|ABMS)\b').hasMatch(combinedJurisdiction);

    return Column(
      children: [
        // Row 1
        Row(
          children: [
            // Card 1: License / Registration
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFEFF6FF),
                borderColor: const Color(0xFFDBEAFE),
                iconBgColor: const Color(0x333B82F6), // rgba(59,130,246,0.2)
                iconColor: const Color(0xFF3B82F6),
                icon: Icons.assignment_ind_outlined,
                title: isUsJurisdiction ? 'DEA License' : 'License Number',
                value: deaLicense,
                valueColor: const Color(0xFF1D4ED8),
              ),
            ),
            const SizedBox(width: 16),

            // Card 2: Medical Council / Education Credit
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFECFDF5),
                borderColor: const Color(0xFFD1FAE5),
                iconBgColor: const Color(0x3310B981), // rgba(16,185,129,0.2)
                iconColor: const Color(0xFF10B981),
                icon: Icons.school_outlined,
                title: isUsJurisdiction ? 'Education Credit' : 'Medical Council',
                value: educationCredits,
                valueColor: const Color(0xFF047857),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Row 2
        Row(
          children: [
            // Card 3: Certifications (Node 10:8252)
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFFFF7ED),
                borderColor: const Color(0xFFFFEDD5),
                iconBgColor: const Color(0x33F97316), // rgba(249,115,22,0.2)
                iconColor: const Color(0xFFF97316),
                icon: Icons.workspace_premium_outlined,
                title: 'Certifications',
                value: certifications,
                valueColor: const Color(0xFFC2410C),
              ),
            ),
            const SizedBox(width: 16),

            // Card 4: Regulatory Standing / NPDB
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFFAF5FF),
                borderColor: const Color(0xFFF3E8FF),
                iconBgColor: const Color(0x33A855F7), // rgba(168,85,247,0.2)
                iconColor: const Color(0xFFA855F7),
                icon: Icons.shield_outlined,
                title: isUsJurisdiction ? 'NPDB: Letters' : 'Regulatory Standing',
                value: npdbStatus,
                valueColor: const Color(0xFF7E22CE),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Row 3
        Row(
          children: [
            // Card 5: Provider Identifier / Personal NPI
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFFFF1F2),
                borderColor: const Color(0xFFFFE4E6),
                iconBgColor: const Color(0x33F43F5E), // rgba(244,63,94,0.2)
                iconColor: const Color(0xFFF43F5E),
                icon: Icons.person_outline_rounded,
                title: isUsJurisdiction ? 'Personal NPI' : 'Provider Identifier',
                value: npiNumber,
                valueColor: const Color(0xFFBE123C),
              ),
            ),
            const SizedBox(width: 16),

            // Card 6: Practice / Tax ID / EIN Number
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFECFEFF),
                borderColor: const Color(0xFFCFFAFE),
                iconBgColor: const Color(0x3306B6D4), // rgba(6,182,212,0.2)
                iconColor: const Color(0xFF06B6D4),
                icon: Icons.business_outlined,
                title: isUsJurisdiction ? 'EIN Number' : 'Practice / Tax ID',
                value: einNumber,
                valueColor: const Color(0xFF0E7490),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildBentoCard({
    required Color bgColor,
    required Color borderColor,
    required Color iconBgColor,
    required Color iconColor,
    required IconData icon,
    required String title,
    required String value,
    required Color valueColor,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Icon Container (size 32x32, rounded 8px)
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: iconBgColor,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Center(child: Icon(icon, color: iconColor, size: 16)),
          ),
          const SizedBox(height: 12),

          // Title
          Text(
            title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: Color(0xFF191C1D),
              height: 1.42,
            ),
          ),
          const SizedBox(height: 4),

          // Value
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: valueColor,
              height: 1.33,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Card: Identity Verification (Figma Node 10:8288)
  // Background: white, Border: #E1E3E4, Rounded: 16px, Shadow: 0 2px 4px rgba(0,0,0,0.05)
  // Face Recognition + ID Card Scan
  // ==========================================
  Widget _buildIdentityVerificationCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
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
          // Header: Icon + Identity Verification
          Row(
            children: const [
              Icon(
                Icons.verified_user_outlined,
                size: 18,
                color: Color(0xFF28006D),
              ),
              SizedBox(width: 12),
              Expanded(
                child: Text(
                  'Identity Verification',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.1,
                    color: Color(0xFF191C1D),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Row 1: License Verification
          _buildVerificationRow(
            label: 'License Verification',
            isVerified: (_liveVerificationStatus ?? '').toUpperCase() == 'VERIFIED',
            hasDivider: true,
          ),

          // Row 2: Identity & Council Check
          _buildVerificationRow(
            label: 'Identity & Council Check',
            isVerified: (_liveVerificationStatus ?? '').toUpperCase() == 'VERIFIED',
            hasDivider: false,
          ),
        ],
      ),
    );
  }

  Widget _buildVerificationRow({
    required String label,
    required bool isVerified,
    required bool hasDivider,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 10),
      decoration: BoxDecoration(
        border: hasDivider
            ? const Border(
                bottom: BorderSide(color: Color(0xFFF3F4F6), width: 1),
              )
            : null,
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Green dot + Label
          Expanded(
            child: Row(
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: Color(0xFF006971),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    label,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.normal,
                      color: Color(0xFF494552),
                      height: 1.42,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Right: VERIFIED pill badge (Node 10:8300, 10:8307)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0x1A006971), // rgba(0,105,113,0.1)
              borderRadius: BorderRadius.circular(4),
            ),
            child: const Text(
              'VERIFIED',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                letterSpacing: 0.5,
                color: Color(0xFF006971),
                height: 1.33,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Submitted Credential Documents
  // ==========================================
  Widget _buildSubmittedDocumentsSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(
                child: Text(
                  'Submitted Documents',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: Color(0xFF191C1D),
                  ),
                ),
              ),
              if (_isUploading)
                const Padding(
                  padding: EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  ),
                ),
              TextButton.icon(
                key: const Key('upload_document_btn'),
                onPressed: _isUploading ? null : () => _showUpdateModal(context),
                icon: const Icon(Icons.upload_file_outlined, size: 16),
                label: const Text('Upload Document'),
                style: TextButton.styleFrom(
                  foregroundColor: const Color(0xFF28006D),
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  textStyle: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (_documents.isEmpty)
            const Text(
              'No credential documents uploaded yet.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF7A7583),
              ),
            )
          else
            ..._documents.map((doc) {
              final statusUpper = doc.verificationStatus.toUpperCase();
              final isVerified = statusUpper == 'VERIFIED';
              final isRejected = statusUpper == 'REJECTED';
              final statusLabel = isVerified
                  ? 'Verified'
                  : (isRejected ? 'Rejected' : 'Pending Review');
              final statusBg = isVerified
                  ? const Color(0x1A006971)
                  : (isRejected
                        ? const Color(0xFFFFDAD6)
                        : const Color(0xFFFFF3E0));
              final statusFg = isVerified
                  ? const Color(0xFF006971)
                  : (isRejected
                        ? const Color(0xFFBA1A1A)
                        : const Color(0xFFB45309));
              final label = doc.documentType.replaceAll('_', ' ');
              final fileLabel = doc.fileName ?? 'Document #${doc.id.substring(0, doc.id.length >= 6 ? 6 : doc.id.length)}';
              return Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.description_outlined,
                      size: 20,
                      color: Color(0xFF28006D),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            label,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF191C1D),
                            ),
                          ),
                          Text(
                            fileLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 11,
                              color: Color(0xFF7A7583),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusBg,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        statusLabel,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: statusFg,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: 'Preview Document',
                      icon: const Icon(Icons.visibility_outlined, size: 18, color: Color(0xFF28006D)),
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      onPressed: () => _previewDocument(doc),
                    ),
                    IconButton(
                      tooltip: 'Download Document',
                      icon: const Icon(Icons.download_outlined, size: 18, color: Color(0xFF006971)),
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      onPressed: () => _downloadDocument(doc),
                    ),
                  ],
                ),
              );
            }),
        ],
      ),
    );
  }

  // ==========================================
  // Footer Verification Status & Sync (Figma Node 10:8309)
  // ==========================================
  Widget _buildFooterStatus(String lastSyncTime) {
    final statusText = (_liveVerificationStatus != null && _liveVerificationStatus!.isNotEmpty)
        ? 'Verification Status: $_liveVerificationStatus'
        : 'Verification Status: Pending Review';
    return Column(
      children: [
        Center(
          child: Text(
            statusText,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.normal,
              color: Color(0xFF7A7583),
              height: 1.5,
            ),
          ),
        ),
        const SizedBox(height: 4),
        Center(
          child: Text(
            lastSyncTime,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 10,
              fontWeight: FontWeight.normal,
              color: Color(0xFF7A7583),
              height: 1.5,
            ),
          ),
        ),
      ],
    );
  }

  // ==========================================
  // Update Credentials Pill Action Bar (Figma Node 10:8200)
  // White pill container + Purple gradient button + Dropdown chevron button
  // ==========================================
  Widget _buildUpdateCredentialsBar(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000), // rgba(0,0,0,0.1)
            offset: Offset(0, 10),
            blurRadius: 15,
            spreadRadius: -3,
          ),
        ],
      ),
      child: Row(
        children: [
          // Gradient Pill Button (Node 10:8203)
          Expanded(
            child: GestureDetector(
              onTap: () {
                _showUpdateModal(context);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                height: 44,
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
                    Icon(Icons.edit_outlined, size: 16, color: Colors.white),
                    SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Update Credentials',
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: Colors.white,
                          height: 1.42,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Options Chevron Button (Node 10:8209, 10:8210)
          GestureDetector(
            onTap: () {
              _showUpdateModal(context);
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 48,
              height: 44,
              alignment: Alignment.center,
              child: const Icon(
                Icons.keyboard_arrow_down_rounded,
                size: 22,
                color: Color(0xFF494552),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _previewDocument(DoctorDocumentItem doc) async {
    if (_doctorId == null) return;
    try {
      final result = await DoctorService().fetchDocumentFileBytes(
        doctorId: _doctorId!,
        docId: doc.id,
      );
      if (!mounted) return;
      final isPdf = result.mimeType.toLowerCase().contains('pdf') ||
          (doc.fileName ?? '').toLowerCase().endsWith('.pdf');
      if (isPdf) {
        await Printing.layoutPdf(
          name: doc.fileName ?? '${doc.documentType}.pdf',
          onLayout: (_) async => result.bytes,
        );
        return;
      }
      await showDialog<void>(
        context: context,
        builder: (dCtx) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        doc.fileName ?? doc.documentType.replaceAll('_', ' '),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close),
                      onPressed: () => Navigator.pop(dCtx),
                    ),
                  ],
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 420),
                child: Image.memory(result.bytes, fit: BoxFit.contain),
              ),
              const SizedBox(height: 12),
            ],
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  Future<void> _downloadDocument(DoctorDocumentItem doc) async {
    if (_doctorId == null) return;
    try {
      final result = await DoctorService().fetchDocumentFileBytes(
        doctorId: _doctorId!,
        docId: doc.id,
        download: true,
      );
      final dir = await getApplicationDocumentsDirectory();
      final safeName = (doc.fileName ?? '${doc.documentType}_${doc.id}.bin')
          .replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final outFile = File('${dir.path}${Platform.pathSeparator}$safeName');
      await outFile.writeAsBytes(result.bytes);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved $safeName (${result.bytes.length} bytes)'),
          backgroundColor: const Color(0xFF006971),
          action: SnackBarAction(
            label: 'Share',
            textColor: Colors.white,
            onPressed: () {
              Printing.sharePdf(bytes: result.bytes, filename: safeName);
            },
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Download failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  // ==========================================
  // Update Credentials Modal Sheet
  // ==========================================
  void _showUpdateModal(BuildContext context) {
    String selectedDocType = 'MEDICAL_LICENSE';
    const docTypes = <Map<String, String>>[
      {'value': 'MEDICAL_LICENSE', 'label': 'Medical License'},
      {'value': 'GOVERNMENT_ID', 'label': 'Government ID'},
      {'value': 'AFFILIATION_LETTER', 'label': 'Affiliation Letter'},
    ];

    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (modalCtx, setModalState) {
            return Padding(
              padding: const EdgeInsets.fromLTRB(24, 20, 24, 32),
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
                  const SizedBox(height: 20),
                  const Text(
                    'Update Clinical Credentials',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.bold,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Submit revised medical licenses, certifications, or registration documents (PDF, JPG, PNG) for administrative board verification.',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.normal,
                      color: Color(0xFF494552),
                      height: 1.42,
                    ),
                  ),
                  const SizedBox(height: 16),
                  DropdownButtonFormField<String>(
                    initialValue: selectedDocType,
                    decoration: InputDecoration(
                      labelText: 'Document Type',
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                    ),
                    items: docTypes
                        .map(
                          (item) => DropdownMenuItem<String>(
                            value: item['value'],
                            child: Text(item['label']!),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val != null) {
                        setModalState(() => selectedDocType = val);
                      }
                    },
                  ),
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(ctx),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9999),
                            ),
                          ),
                          child: const Text('Cancel'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            Navigator.pop(ctx);
                            _pickAndUploadDocument(selectedDocType);
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF28006D),
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(vertical: 14),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(9999),
                            ),
                          ),
                          child: const Text('Upload Document'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _pickAndUploadDocument(String documentType) async {
    try {
      final picked = await _filePickerChannel.invokeMapMethod<String, dynamic>(
        'pickCredentialDocument',
      );
      if (picked == null || !mounted) return;

      final fileName = picked['name']?.toString() ?? 'credential.pdf';
      final rawBytes = picked['bytes'];
      if (rawBytes is! Uint8List || rawBytes.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Selected file could not be read.'),
            backgroundColor: Color(0xFFBA1A1A),
          ),
        );
        return;
      }

      final lower = fileName.toLowerCase();
      if (!lower.endsWith('.pdf') &&
          !lower.endsWith('.jpg') &&
          !lower.endsWith('.jpeg') &&
          !lower.endsWith('.png')) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Please select a PDF, JPG, JPEG, or PNG file.'),
            backgroundColor: Color(0xFFBA1A1A),
          ),
        );
        return;
      }

      var doctorId = _doctorId;
      if (doctorId == null || doctorId.isEmpty) {
        final profile = await DoctorService().getMyProfile();
        doctorId = profile.id;
      }

      setState(() => _isUploading = true);
      await DoctorService().uploadCredentialDocument(
        doctorId: doctorId,
        documentType: documentType,
        fileName: fileName,
        bytes: rawBytes,
      );
      await _loadLiveCredentials();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('$fileName uploaded — status: Pending Review'),
          backgroundColor: const Color(0xFF006971),
        ),
      );
    } on PlatformException catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.message ?? 'Could not pick credential document.'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Upload failed: $e'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _isUploading = false);
      }
    }
  }

  // ==========================================
  // Floating Bottom Navigation Shell (Figma Node 10:8171)
  // Width: 351px, Height: 82px, Rounded: 9999px
  // Tab 4 (Profile) is active with Cyan Highlight Pill (#76F1FF)
  // ==========================================
}
