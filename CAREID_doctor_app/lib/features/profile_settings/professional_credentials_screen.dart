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
  String? _liveDeaLicense;
  String? _liveLicenseNumber;
  String? _liveIssuingBody;
  String? _liveLicenseExpiry;
  String? _liveEducationCredit;
  String? _liveCertificationsText;
  String? _liveNpdbLetters;
  String? _livePersonalNpi;
  String? _liveGroupNpi;
  String? _liveEinNumber;
  String? _liveVerificationStatus;
  String? _liveVerificationNotes;
  String? _liveCreatedAt;
  final Set<String> _revealedKeys = <String>{};
  List<DoctorDocumentItem> _documents = [];
  bool _isUploading = false;

  String _maskSensitive(String key, String value) {
    if (value.isEmpty || value == 'Not provided') return 'Not provided';
    if (_revealedKeys.contains(key)) return value;
    if (value.length <= 4) return '•' * value.length;
    final tail = value.substring(value.length - 4);
    return '${'•' * (value.length - 4).clamp(2, 8)}$tail';
  }

  String? _cleanOrNull(String? raw) {
    if (raw == null) return null;
    final t = raw.trim();
    return t.isEmpty ? null : t;
  }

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
      setState(() {
        _doctorId = profile.id;
        _liveDeaLicense = _cleanOrNull(profile.deaLicense);
        _liveLicenseNumber = _cleanOrNull(profile.licenseNumber);
        _liveIssuingBody = _cleanOrNull(profile.medicalCouncil);
        _liveLicenseExpiry = _cleanOrNull(profile.registrationExpiryDate);
        _liveEducationCredit = _cleanOrNull(profile.educationCredit);
        _liveCertificationsText = _cleanOrNull(profile.certificationsText);
        _liveNpdbLetters = _cleanOrNull(profile.npdbLetters);
        _livePersonalNpi = _cleanOrNull(profile.personalNpi);
        _liveGroupNpi = _cleanOrNull(profile.groupNpi);
        _liveEinNumber = _cleanOrNull(profile.einNumber);
        _liveVerificationStatus = profile.verificationStatus;
        _liveVerificationNotes = profile.verificationNotes;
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
        _liveDeaLicense ??
        _cleanOrNull(widget.deaLicense) ??
        _cleanOrNull(args?['deaLicense'] as String?) ??
        'Not provided';
    final educationCredits =
        _liveEducationCredit ??
        _cleanOrNull(widget.educationCredits) ??
        _cleanOrNull(args?['educationCredits'] as String?) ??
        'Not provided';
    final certifications =
        _liveCertificationsText ??
        _cleanOrNull(widget.certifications) ??
        _cleanOrNull(args?['certifications'] as String?) ??
        'Not provided';
    final npdbStatus =
        _liveNpdbLetters ??
        _cleanOrNull(widget.npdbStatus) ??
        _cleanOrNull(args?['npdbStatus'] as String?) ??
        'Not provided';
    final npiNumber =
        _livePersonalNpi ??
        _cleanOrNull(widget.npiNumber) ??
        _cleanOrNull(args?['npiNumber'] as String?) ??
        'Not provided';
    final groupNpi =
        _liveGroupNpi ??
        _cleanOrNull(args?['groupNpi'] as String?) ??
        'Not provided';
    final licenseNumber = _liveLicenseNumber ?? 'Not provided';
    final issuingBody = _liveIssuingBody ?? 'Not provided';
    final licenseExpiry = _liveLicenseExpiry ?? 'Not provided';
    final einNumber =
        _liveEinNumber ??
        _cleanOrNull(widget.einNumber) ??
        _cleanOrNull(args?['einNumber'] as String?) ??
        'Not provided';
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
                        licenseNumber: licenseNumber,
                        issuingBody: issuingBody,
                        licenseExpiry: licenseExpiry,
                        educationCredits: educationCredits,
                        certifications: certifications,
                        npdbStatus: npdbStatus,
                        npiNumber: npiNumber,
                        groupNpi: groupNpi,
                        einNumber: einNumber,
                      ),
                      const SizedBox(height: 24),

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
    required String licenseNumber,
    required String issuingBody,
    required String licenseExpiry,
    required String educationCredits,
    required String certifications,
    required String npdbStatus,
    required String npiNumber,
    required String groupNpi,
    required String einNumber,
  }) {
    final licenseCard = _buildBentoCard(
      bgColor: const Color(0xFFFFF7ED),
      borderColor: const Color(0xFFFFEDD5),
      iconBgColor: const Color(0x33F97316),
      iconColor: const Color(0xFFF97316),
      icon: Icons.badge_outlined,
      title: 'License',
      value: licenseNumber,
      valueColor: const Color(0xFFC2410C),
    );
    final issuingCard = _buildBentoCard(
      bgColor: const Color(0xFFFAF5FF),
      borderColor: const Color(0xFFF3E8FF),
      iconBgColor: const Color(0x33A855F7),
      iconColor: const Color(0xFFA855F7),
      icon: Icons.account_balance_outlined,
      title: 'Issuing Body',
      value: issuingBody,
      valueColor: const Color(0xFF7E22CE),
    );
    final expiryCard = _buildBentoCard(
      bgColor: const Color(0xFFF0FDF4),
      borderColor: const Color(0xFFDCFCE7),
      iconBgColor: const Color(0x3322C55E),
      iconColor: const Color(0xFF16A34A),
      icon: Icons.event_outlined,
      title: 'License Expiry Date',
      value: licenseExpiry,
      valueColor: const Color(0xFF15803D),
    );

    return Column(
      children: [
        // Row 1 (2 columns): DEA | Personal NPI
        Row(
          children: [
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFEFF6FF),
                borderColor: const Color(0xFFDBEAFE),
                iconBgColor: const Color(0x333B82F6),
                iconColor: const Color(0xFF3B82F6),
                icon: Icons.assignment_ind_outlined,
                title: 'DEA',
                value: _maskSensitive('deaLicense', deaLicense),
                valueColor: const Color(0xFF1D4ED8),
                sensitiveKey: deaLicense != 'Not provided' ? 'deaLicense' : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFFFF1F2),
                borderColor: const Color(0xFFFFE4E6),
                iconBgColor: const Color(0x33F43F5E),
                iconColor: const Color(0xFFF43F5E),
                icon: Icons.person_outline_rounded,
                title: 'Personal NPI',
                value: _maskSensitive('personalNpi', npiNumber),
                valueColor: const Color(0xFFBE123C),
                sensitiveKey: npiNumber != 'Not provided' ? 'personalNpi' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Row 2 (3 columns on wide screens; readable 2+1 on narrow screens)
        LayoutBuilder(
          builder: (context, constraints) {
            if (constraints.maxWidth >= 480) {
              return Row(
                children: [
                  Expanded(child: licenseCard),
                  const SizedBox(width: 12),
                  Expanded(child: issuingCard),
                  const SizedBox(width: 12),
                  Expanded(child: expiryCard),
                ],
              );
            }
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: licenseCard),
                    const SizedBox(width: 16),
                    Expanded(child: issuingCard),
                  ],
                ),
                const SizedBox(height: 16),
                expiryCard,
              ],
            );
          },
        ),
        const SizedBox(height: 16),

        // Row 3 (2 columns): Group NPI | EIN Number
        Row(
          children: [
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFEEF2FF),
                borderColor: const Color(0xFFE0E7FF),
                iconBgColor: const Color(0x336366F1),
                iconColor: const Color(0xFF4F46E5),
                icon: Icons.groups_outlined,
                title: 'Group NPI',
                value: _maskSensitive('groupNpi', groupNpi),
                valueColor: const Color(0xFF3730A3),
                sensitiveKey: groupNpi != 'Not provided' ? 'groupNpi' : null,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: _buildBentoCard(
                bgColor: const Color(0xFFECFEFF),
                borderColor: const Color(0xFFCFFAFE),
                iconBgColor: const Color(0x3306B6D4),
                iconColor: const Color(0xFF06B6D4),
                icon: Icons.business_outlined,
                title: 'EIN Number',
                value: _maskSensitive('einNumber', einNumber),
                valueColor: const Color(0xFF0E7490),
                sensitiveKey: einNumber != 'Not provided' ? 'einNumber' : null,
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        // Row 4: Education Credit
        SizedBox(
          width: double.infinity,
          child: _buildBentoCard(
            bgColor: const Color(0xFFECFDF5),
            borderColor: const Color(0xFFD1FAE5),
            iconBgColor: const Color(0x3310B981),
            iconColor: const Color(0xFF10B981),
            icon: Icons.school_outlined,
            title: 'Education Credit',
            value: educationCredits,
            valueColor: const Color(0xFF047857),
          ),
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
    String? sensitiveKey,
  }) {
    final isRevealed = sensitiveKey != null && _revealedKeys.contains(sensitiveKey);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: borderColor, width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: iconBgColor,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Center(child: Icon(icon, color: iconColor, size: 16)),
              ),
              if (sensitiveKey != null)
                InkWell(
                  key: Key('reveal_$sensitiveKey'),
                  onTap: () {
                    setState(() {
                      if (isRevealed) {
                        _revealedKeys.remove(sensitiveKey);
                      } else {
                        _revealedKeys.add(sensitiveKey);
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(12),
                  child: Padding(
                    padding: const EdgeInsets.all(4),
                    child: Icon(
                      isRevealed
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                      size: 16,
                      color: valueColor,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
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
          Text(
            value,
            maxLines: 2,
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
              final label = doc.displayLabel;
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
                    if (isVerified || isRejected)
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
                    IconButton(
                      key: Key('delete_credential_doc_${doc.id}'),
                      tooltip: 'Delete Document',
                      icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFBA1A1A)),
                      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
                      padding: EdgeInsets.zero,
                      onPressed: () => _confirmAndDeleteDocument(doc),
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
          // Gradient Pill Button (Doctor-only Edit Credentials)
          Expanded(
            child: GestureDetector(
              key: const Key('edit_credentials_btn'),
              onTap: () {
                _showEditCredentialsSheet(context);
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
                        'Edit Credentials',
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

          // Options Chevron Button (Upload Document)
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

  void _showEditCredentialsSheet(BuildContext context) {
    final formKey = GlobalKey<FormState>();
    final deaCtrl = TextEditingController(text: _liveDeaLicense ?? '');
    final eduCtrl = TextEditingController(text: _liveEducationCredit ?? '');
    final certCtrl = TextEditingController(text: _liveCertificationsText ?? '');
    final npdbCtrl = TextEditingController(text: _liveNpdbLetters ?? '');
    final npiCtrl = TextEditingController(text: _livePersonalNpi ?? '');
    final groupNpiCtrl = TextEditingController(text: _liveGroupNpi ?? '');
    final einCtrl = TextEditingController(text: _liveEinNumber ?? '');
    bool saving = false;
    String? errorMsg;

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (sheetCtx) {
        return StatefulBuilder(
          builder: (ctx, setSheetState) {
            return Padding(
              padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
              child: Container(
                padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
                ),
                child: SingleChildScrollView(
                  child: Form(
                    key: formKey,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text(
                              'Edit Credentials',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 18,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF191C1D),
                              ),
                            ),
                            IconButton(
                              onPressed: saving ? null : () => Navigator.pop(ctx),
                              icon: const Icon(Icons.close_rounded),
                            ),
                          ],
                        ),
                        const SizedBox(height: 12),
                        if (errorMsg != null) ...[
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFDAD6),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              errorMsg!,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                color: Color(0xFF93000A),
                              ),
                            ),
                          ),
                          const SizedBox(height: 12),
                        ],
                        TextFormField(
                          controller: deaCtrl,
                          decoration: const InputDecoration(
                            labelText: 'DEA *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'DEA is required';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: npiCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Personal NPI *',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final t = (v ?? '').trim();
                            if (t.isEmpty) return 'Personal NPI is required';
                            final digits = t.replaceAll(RegExp(r'\D'), '');
                            if (digits.length != 10 || t.replaceAll(RegExp(r'[\s-]'), '') != digits) {
                              return 'Personal NPI must be 10 digits';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: groupNpiCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Group NPI',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final t = (v ?? '').trim();
                            if (t.isEmpty) return null;
                            final digits = t.replaceAll(RegExp(r'\D'), '');
                            if (digits.length != 10 || t.replaceAll(RegExp(r'[\s-]'), '') != digits) {
                              return 'Group NPI must be 10 digits';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: einCtrl,
                          decoration: const InputDecoration(
                            labelText: 'EIN Number',
                            border: OutlineInputBorder(),
                          ),
                          validator: (v) {
                            final t = (v ?? '').trim().replaceAll(RegExp(r'\s+'), '');
                            if (t.isEmpty) return null;
                            if (!RegExp(r'^\d{2}-?\d{7}$').hasMatch(t)) {
                              return 'EIN Number must be XX-XXXXXXX';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 12),
                        TextFormField(
                          controller: eduCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Education Credit',
                            border: OutlineInputBorder(),
                          ),
                        ),
                        const SizedBox(height: 20),
                        SizedBox(
                          width: double.infinity,
                          height: 48,
                          child: ElevatedButton(
                            onPressed: saving
                                ? null
                                : () async {
                                    if (!formKey.currentState!.validate()) return;
                                    setSheetState(() {
                                      saving = true;
                                      errorMsg = null;
                                    });
                                    try {
                                      final updated = await DoctorService()
                                          .updateMyProfessionalCredentials(
                                        deaLicense: deaCtrl.text,
                                        educationCredit: eduCtrl.text,
                                        certificationsText: certCtrl.text,
                                        npdbLetters: npdbCtrl.text,
                                        personalNpi: npiCtrl.text,
                                        groupNpi: groupNpiCtrl.text,
                                        einNumber: einCtrl.text,
                                      );
                                      if (!mounted) return;
                                      setState(() {
                                        _liveDeaLicense = _cleanOrNull(updated.deaLicense);
                                        _liveEducationCredit = _cleanOrNull(updated.educationCredit);
                                        _liveCertificationsText = _cleanOrNull(updated.certificationsText);
                                        _liveNpdbLetters = _cleanOrNull(updated.npdbLetters);
                                        _livePersonalNpi = _cleanOrNull(updated.personalNpi);
                                        _liveGroupNpi = _cleanOrNull(updated.groupNpi);
                                        _liveEinNumber = _cleanOrNull(updated.einNumber);
                                      });
                                      if (ctx.mounted) Navigator.pop(ctx);
                                      if (mounted) {
                                        ScaffoldMessenger.of(context).showSnackBar(
                                          const SnackBar(
                                            content: Text('Professional credentials updated.'),
                                          ),
                                        );
                                      }
                                    } catch (e) {
                                      setSheetState(() {
                                        saving = false;
                                        errorMsg = e.toString().replaceFirst('Exception: ', '');
                                      });
                                    }
                                  },
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF5B14B8),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                            ),
                            child: saving
                                ? const SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Save Credentials'),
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

  Future<void> _confirmAndDeleteDocument(DoctorDocumentItem doc) async {
    if (_doctorId == null) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dCtx) => AlertDialog(
        title: const Text('Delete Document?'),
        content: const Text(
          'Are you sure you want to delete this uploaded document? This action cannot be undone.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dCtx, false),
            child: const Text('Cancel'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(dCtx, true),
            style: TextButton.styleFrom(foregroundColor: const Color(0xFFBA1A1A)),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    try {
      await DoctorService().deleteDocument(
        doctorId: _doctorId!,
        docId: doc.id,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Document deleted successfully.'),
          backgroundColor: Color(0xFF006971),
        ),
      );
      await _loadLiveCredentials();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Delete failed: ${e.toString().replaceFirst('Exception: ', '')}'),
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
    String selectedDocType = 'CERTIFICATION_UPLOAD';
    const docTypes = <Map<String, String>>[
      {'value': 'CERTIFICATION_UPLOAD', 'label': 'Certification Upload'},
      {'value': 'NPDB_LETTERS_UPLOAD', 'label': 'NPDB Letters Upload'},
      {'value': 'LICENSE_UPLOAD', 'label': 'License Upload'},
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
