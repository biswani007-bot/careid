import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../qr/data/qr_service.dart';
import '../../data/insurance_share_service.dart';
import '../../data/mock_insurance_repository.dart';
import '../../domain/models/insurance_models.dart';
import '../widgets/insurance_assets.dart';

/// Screen 7: Insurance Card Details (`20:20890`)
class InsuranceCardDetailsPage extends StatelessWidget {
  final InsurancePolicy? policyOverride;

  const InsuranceCardDetailsPage({super.key, this.policyOverride});

  void _showZoomableImage(BuildContext context, Uint8List bytes) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              panEnabled: true,
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(bytes, fit: BoxFit.contain),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 28),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final routeArg = ModalRoute.of(context)?.settings.arguments;
    final initialPolicy =
        policyOverride ??
        (routeArg is InsurancePolicy
            ? routeArg
            : MockInsuranceRepository.instance.primaryPolicy);

    return ListenableBuilder(
      listenable: MockInsuranceRepository.instance,
      builder: (context, _) {
        InsurancePolicy? policy = initialPolicy;
        if (policy != null) {
          final match = MockInsuranceRepository.instance.allPolicies.where(
            (p) => p.id == policy!.id,
          );
          if (match.isNotEmpty) {
            policy = match.first;
          }
        }

        if (policy == null) {
          return Scaffold(
            backgroundColor: const Color(0xFFF8F9FF),
            appBar: AppBar(
              title: Text(
                'Insurance Card Details',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                ),
              ),
              backgroundColor: const Color(0xFFF8F9FF),
              elevation: 0,
              leading: IconButton(
                icon: const Icon(Icons.arrow_back, color: Color(0xFF28006D)),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24.0),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.credit_card_off_outlined,
                      size: 64,
                      color: Color(0xFF757575),
                    ),
                    const SizedBox(height: 16),
                    Text(
                      'No Insurance Card Available',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Please add an insurance card to view details.',
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 24),
                    ElevatedButton(
                      onPressed: () {
                        Navigator.of(context)
                            .pushReplacementNamed(AppRoutes.addInsuranceMethod);
                      },
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF3F1D8B),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 24,
                          vertical: 12,
                        ),
                      ),
                      child: Text(
                        'Add Insurance',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }

        final activePolicy = policy;
        return Scaffold(
          backgroundColor: const Color(0xFFF8F9FF),
          body: SafeArea(
            bottom: false,
            child: Column(
              children: [
                _buildTopAppBar(context, activePolicy),
                Expanded(
                  child: RefreshIndicator(
                    onRefresh: () =>
                        MockInsuranceRepository.instance.syncWithBackend(),
                    color: const Color(0xFF3F1D8B),
                    child: SingleChildScrollView(
                      physics: const AlwaysScrollableScrollPhysics(
                        parent: BouncingScrollPhysics(),
                      ),
                      padding: EdgeInsets.fromLTRB(
                        16,
                        16,
                        16,
                        128 + MediaQuery.of(context).padding.bottom,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildCardPreview(context, activePolicy),
                          const SizedBox(height: 18),
                          _buildMainInfoCard(activePolicy),
                          const SizedBox(height: 16),
                          _buildStatusHealthGauge(activePolicy),
                          const SizedBox(height: 22),
                          _buildQuickActionsGrid(context, activePolicy),
                          const SizedBox(height: 20),
                          _buildRemoveRecordAction(context, activePolicy),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
        );
      },
    );
  }

  Widget _buildTopAppBar(BuildContext context, InsurancePolicy policy) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: const Color(0xFFF8F9FF),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Row(
              children: [
                GestureDetector(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.insuranceDashboard);
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(shape: BoxShape.circle),
                    child: Center(
                      child: SvgPicture.asset(
                        InsuranceAssets.backArrow,
                        width: 16,
                        height: 16,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Insurance Details',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 18,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
              ],
            ),
          ),
          PopupMenuButton<String>(
            icon: const Icon(
              Icons.more_vert,
              color: Color(0xFF494552),
              size: 20,
            ),
            tooltip: 'Insurance options',
            onSelected: (value) {
              if (value == 'delete') {
                _confirmAndDeletePolicy(context, policy);
              }
            },
            itemBuilder: (ctx) => const [
              PopupMenuItem<String>(
                value: 'delete',
                child: Row(
                  children: [
                    Icon(
                      Icons.delete_outline,
                      color: Color(0xFFBA1A1A),
                      size: 18,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Delete Insurance Card',
                      style: TextStyle(color: Color(0xFFBA1A1A)),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCardPreview(BuildContext context, InsurancePolicy policy) {
    return _InsuranceCardVisualPreview(
      policy: policy,
      onZoom: (bytes) => _showZoomableImage(context, bytes),
    );
  }

  Widget _buildMainInfoCard(InsurancePolicy policy) {
    final expiryDisplay = policy.expiryDate.trim().isNotEmpty
        ? policy.expiryDate.trim()
        : 'Not specified';
    final deductibleDisplay = policy.deductibleAnnual.trim().isNotEmpty
        ? policy.deductibleAnnual.trim()
        : 'None on file';
    final insTypeDisplay = policy.insuranceType.trim().isNotEmpty
        ? policy.insuranceType.trim()
        : 'Health';
    final policyNumDisplay = policy.policyNumber.trim().isNotEmpty
        ? policy.policyNumber.trim()
        : 'Not specified';

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE6E0EE)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Insurance Provider',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      policy.providerName.trim().isNotEmpty
                          ? policy.providerName.trim()
                          : 'Insurance Provider',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF75F2FE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  policy.status.isNotEmpty
                      ? policy.status.toUpperCase()
                      : 'ACTIVE',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.6,
                    color: const Color(0xFF006D76),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE5EEFF)),
          const SizedBox(height: 12),
          _buildInfoRow('Insurance Type', insTypeDisplay),
          const SizedBox(height: 10),
          _buildInfoRow('Policy Number', policyNumDisplay),
          if (policy.groupNumber.trim().isNotEmpty) ...[
            const SizedBox(height: 10),
            _buildInfoRow('Group Number', policy.groupNumber.trim()),
          ],
          const SizedBox(height: 10),
          _buildInfoRow('Expiry Date', expiryDisplay),
          const SizedBox(height: 10),
          _buildInfoRow('Deductible', deductibleDisplay),
        ],
      ),
    );
  }

  Widget _buildInfoRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.end,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusHealthGauge(InsurancePolicy policy) {
    final bool isVerified =
        policy.verificationStatus.toUpperCase() == 'VERIFIED';
    final bool isActive = policy.status.toUpperCase() == 'ACTIVE';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 20, horizontal: 20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white.withOpacity(0.8)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isActive
                    ? Icons.check_circle_outline
                    : Icons.pause_circle_outline,
                color: isActive
                    ? const Color(0xFF006971)
                    : const Color(0xFFBA1A1A),
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                'Policy Status: ${policy.status.toUpperCase()}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isActive
                      ? const Color(0xFF006971)
                      : const Color(0xFFBA1A1A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.center,
            children: [
              if (policy.ocrStatus != null && policy.ocrStatus!.isNotEmpty)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: policy.ocrStatusLabel == 'Approved'
                        ? const Color(0xFFE6F4F1)
                        : const Color(0xFFF3F4F5),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    'Document OCR: ${policy.ocrStatusLabel}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: policy.ocrStatusLabel == 'Approved'
                          ? const Color(0xFF006971)
                          : const Color(0xFF494552),
                    ),
                  ),
                ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: isVerified
                      ? const Color(0xFFE6F4F1)
                      : const Color(0xFFFFF4E5),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  'Insurance Verification: ${policy.policyVerificationLabel}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: isVerified
                        ? const Color(0xFF006971)
                        : const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isVerified
                ? 'Insurer verification confirmed by CareID Network.'
                : (policy.ocrStatusLabel == 'Approved'
                      ? 'Document OCR has been approved. Policy-level insurer verification remains ${policy.policyVerificationLabel.toLowerCase()}.'
                      : 'Card uploaded. Insurer verification status: ${policy.policyVerificationLabel}.'),
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context, InsurancePolicy policy) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'QUICK ACTIONS',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.6,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: 1.65,
          children: [
            // 1. Share Policy
            GestureDetector(
              onTap: () {
                final shareText =
                    '''
CareID Digital Insurance Card
Provider: ${policy.providerName}
Policy Number: ${policy.policyNumber}
Insurance Type: ${policy.insuranceType}
Valid Up To: ${policy.expiryDate}
Status: ${policy.status}
Shared via CareID Mobile
''';
                Share.share(
                  shareText,
                  subject: '${policy.providerName} Insurance Card',
                );
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(14),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x3328006D),
                      blurRadius: 10,
                      offset: Offset(0, 4),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.sharePolicyIcon,
                      width: 22,
                      height: 20,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.share,
                        color: Colors.white,
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Share Policy',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Digital QR (Insurance-Specific)
            GestureDetector(
              onTap: () async {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const Center(
                    child: CircularProgressIndicator(color: Color(0xFF28006D)),
                  ),
                );
                final res = await QrService.instance.generateEntityQr(
                  entityId: policy.id,
                  entityType: 'INSURANCE',
                  validityDays: 30,
                );
                if (!context.mounted) return;
                Navigator.of(context).pop(); // Close loading

                if (res.isSuccess && res.data != null) {
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(20),
                      ),
                      title: Text(
                        'Insurance Verification QR',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.bold,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                      content: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(
                                color: const Color(0xFFCBC4D4).withOpacity(0.5),
                              ),
                            ),
                            child: Icon(
                              Icons.qr_code_2,
                              size: 160,
                              color: const Color(0xFF28006D),
                            ),
                          ),
                          const SizedBox(height: 12),
                          Text(
                            policy.providerName,
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 16,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Policy: ${policy.maskedPolicyNumber}',
                            style: GoogleFonts.robotoMono(
                              fontSize: 13,
                              color: const Color(0xFF494552),
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Scan with any CareID authorized scanner to verify coverage.',
                            textAlign: TextAlign.center,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF757575),
                            ),
                          ),
                        ],
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.of(ctx).pop(),
                          child: const Text('Close'),
                        ),
                      ],
                    ),
                  );
                } else {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.errorMessage ?? 'Failed to generate insurance QR',
                      ),
                      backgroundColor: const Color(0xFFBA1A1A),
                    ),
                  );
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E4FE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.qrPolicyIcon,
                      width: 22,
                      height: 20,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.qr_code,
                        color: Color(0xFF0B1C30),
                        size: 22,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Digital QR',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Download PDF
            GestureDetector(
              onTap: () async {
                showDialog(
                  context: context,
                  barrierDismissible: false,
                  builder: (_) => const Center(
                    child: CircularProgressIndicator(color: Color(0xFF28006D)),
                  ),
                );
                try {
                  final result = await InsuranceShareService.instance
                      .downloadInsuranceCardPdf(
                        policy: policy,
                        selection: const InsuranceShareSelection(
                          includeProviderName: true,
                          includePolicyNumber: true,
                          maskPolicyNumber: false,
                          includeInsuranceType: true,
                          includeExpiryDate: true,
                          includeStatus: true,
                          includeGroupNumber: true,
                          includeCoverageDetails: true,
                        ),
                      );
                  if (!context.mounted) return;
                  Navigator.of(context).pop(); // Close loader

                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Saved: ${result.fileName}',
                        style: GoogleFonts.plusJakartaSans(fontSize: 13),
                      ),
                      action: SnackBarAction(
                        label: 'Open',
                        textColor: Colors.amber,
                        onPressed: () {
                          OpenFilex.open(result.filePath);
                        },
                      ),
                      backgroundColor: const Color(0xFF006D76),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  await OpenFilex.open(result.filePath);
                } catch (e) {
                  if (!context.mounted) return;
                  Navigator.of(context).pop();
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Failed to generate PDF: $e'),
                      backgroundColor: const Color(0xFFBA1A1A),
                    ),
                  );
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E4FE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.downloadPdfIcon,
                      width: 20,
                      height: 18,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.picture_as_pdf_outlined,
                        color: Color(0xFF0B1C30),
                        size: 20,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Download PDF',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Edit Details
            GestureDetector(
              onTap: () {
                Navigator.of(context).pushNamed(
                  AppRoutes.insuranceManualReview,
                  arguments: {
                    'initialData': {
                      'providerName': policy.providerName,
                      'policyNumber': policy.policyNumber,
                      'groupNumber': policy.groupNumber,
                      'memberName': policy.memberName,
                      'insuranceType': policy.insuranceType,
                      'validUpTo': policy.expiryDate,
                      'coverageDetails': policy.coverageDetails,
                      'isPrimary': policy.isPrimary,
                    },
                    'policyId': policy.id,
                    'isEditMode': true,
                    'attachedDocumentName': policy.documentName,
                    'attachedDocumentUrl': policy.documentUrl,
                    'attachmentId': policy.attachmentId,
                  },
                );
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFFD3E4FE),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.edit_outlined,
                      color: Color(0xFF0B1C30),
                      size: 22,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Edit Details',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }

  Future<void> _confirmAndDeletePolicy(
    BuildContext context,
    InsurancePolicy policy,
  ) async {
    await showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Delete Insurance Card',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            color: const Color(0xFFBA1A1A),
          ),
        ),
        content: Text(
          'Are you sure you want to delete "${policy.providerName}" (${policy.maskedPolicyNumber}) from your CareID Vault? This will remove the card record from the backend.',
          style: GoogleFonts.plusJakartaSans(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () async {
              Navigator.of(ctx).pop();
              bool dialogOpen = true;
              showDialog(
                context: context,
                barrierDismissible: false,
                builder: (_) => const Center(
                  child: CircularProgressIndicator(color: Color(0xFFBA1A1A)),
                ),
              ).then((_) {
                dialogOpen = false;
              });
              try {
                final res = await MockInsuranceRepository.instance.deletePolicy(
                  policy.id,
                );
                if (!context.mounted) return;

                if (res.isSuccess) {
                  await MockInsuranceRepository.instance.syncWithBackend();
                  if (!context.mounted) return;
                  if (dialogOpen) {
                    dialogOpen = false;
                    Navigator.of(context, rootNavigator: true).pop();
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        'Insurance card deleted successfully',
                        style: GoogleFonts.plusJakartaSans(),
                      ),
                      backgroundColor: const Color(0xFF006D76),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                  Navigator.of(context)
                      .pushReplacementNamed(AppRoutes.insuranceDashboard);
                } else {
                  if (dialogOpen) {
                    dialogOpen = false;
                    Navigator.of(context, rootNavigator: true).pop();
                  }
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text(
                        res.errorMessage ?? 'Failed to delete insurance card',
                      ),
                      backgroundColor: const Color(0xFFBA1A1A),
                      behavior: SnackBarBehavior.floating,
                    ),
                  );
                }
              } finally {
                if (context.mounted && dialogOpen) {
                  dialogOpen = false;
                  Navigator.of(context, rootNavigator: true).pop();
                }
              }
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
  }

  Widget _buildRemoveRecordAction(
    BuildContext context,
    InsurancePolicy policy,
  ) {
    return Center(
      child: GestureDetector(
        onTap: () => _confirmAndDeletePolicy(context, policy),
        behavior: HitTestBehavior.opaque,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SvgPicture.asset(
                  InsuranceAssets.deleteTrashIcon,
                  width: 18,
                  height: 18,
                  errorBuilder: (_, __, ___) => const Icon(
                    Icons.delete_outline,
                    color: Color(0xFFBA1A1A),
                    size: 18,
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  'Remove Insurance Record',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFFBA1A1A),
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

class _InsuranceCardVisualPreview extends StatefulWidget {
  final InsurancePolicy policy;
  final void Function(Uint8List bytes) onZoom;

  const _InsuranceCardVisualPreview({
    required this.policy,
    required this.onZoom,
  });

  @override
  State<_InsuranceCardVisualPreview> createState() =>
      _InsuranceCardVisualPreviewState();
}

class _InsuranceCardVisualPreviewState
    extends State<_InsuranceCardVisualPreview> {
  bool _showBack = false;
  Future<Uint8List?>? _bytesFuture;
  String? _loadedKey;

  String _activeDocKey() {
    if (_showBack && widget.policy.hasBackDocument) {
      return widget.policy.backAttachmentId ??
          widget.policy.backDocumentUrl ??
          '';
    }
    return widget.policy.attachmentId ??
        widget.policy.documentUrl ??
        widget.policy.id;
  }

  void _ensureLoaded() {
    final key = _activeDocKey();
    if (key != _loadedKey) {
      _loadedKey = key;
      _bytesFuture = key.isNotEmpty
          ? MockInsuranceRepository.instance.fetchAttachmentBytes(key)
          : Future.value(null);
    }
  }

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  @override
  void didUpdateWidget(covariant _InsuranceCardVisualPreview oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_showBack || !widget.policy.hasBackDocument) {
      _showBack = _showBack && widget.policy.hasBackDocument;
    }
    _ensureLoaded();
  }

  @override
  Widget build(BuildContext context) {
    final policy = widget.policy;
    final hasBack = policy.hasBackDocument;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (hasBack)
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                _sideToggleButton('Front Side', !_showBack, () {
                  setState(() {
                    _showBack = false;
                    _ensureLoaded();
                  });
                }),
                const SizedBox(width: 8),
                _sideToggleButton('Back Side', _showBack, () {
                  setState(() {
                    _showBack = true;
                    _ensureLoaded();
                  });
                }),
              ],
            ),
          ),
        FutureBuilder<Uint8List?>(
          future: _bytesFuture,
          builder: (context, snapshot) {
            final realBytes = snapshot.data;
            if (snapshot.connectionState == ConnectionState.waiting) {
              return Container(
                width: double.infinity,
                height: 196,
                decoration: BoxDecoration(
                  color: const Color(0xFFECEFF4),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: const Center(
                  child: CircularProgressIndicator(color: Color(0xFF28006D)),
                ),
              );
            }
            if (realBytes != null && realBytes.isNotEmpty) {
              return GestureDetector(
                onTap: () => widget.onZoom(realBytes),
                child: Container(
                  width: double.infinity,
                  height: 204,
                  decoration: BoxDecoration(
                    color: const Color(0xFF0E1726),
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFCBC4D4).withOpacity(0.5),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 16,
                        offset: Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Image.memory(realBytes, fit: BoxFit.contain),
                        ),
                        Positioned(
                          right: 12,
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 9,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.zoom_in,
                                  color: Colors.white,
                                  size: 14,
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  'Tap to zoom',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    color: Colors.white,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            }

            // Compact digital card fallback when no uploaded image is present
            return Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [Color(0xFF28006D), Color(0xFF006971)],
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          policy.providerName.trim().isNotEmpty
                              ? policy.providerName.trim().toUpperCase()
                              : 'INSURANCE PROVIDER',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.8,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 9,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.16),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          (policy.insuranceType.isNotEmpty
                                  ? policy.insuranceType
                                  : 'HEALTH')
                              .toUpperCase(),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF75F2FE),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  if (policy.memberName.trim().isNotEmpty) ...[
                    Text(
                      policy.memberName.trim().toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        letterSpacing: 1.0,
                        color: Colors.white.withOpacity(0.85),
                      ),
                    ),
                    const SizedBox(height: 4),
                  ],
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          policy.maskedPolicyNumber.isNotEmpty
                              ? policy.maskedPolicyNumber
                              : (policy.policyNumber.isNotEmpty
                                    ? policy.policyNumber
                                    : 'Policy not specified'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.robotoMono(
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 1.0,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Text(
                        policy.expiryDate.trim().isNotEmpty
                            ? 'Exp: ${policy.expiryDate.trim()}'
                            : 'Exp: Not specified',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white.withOpacity(0.85),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          },
        ),
      ],
    );
  }

  Widget _sideToggleButton(String label, bool active, VoidCallback onTap) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
        decoration: BoxDecoration(
          color: active ? const Color(0xFF28006D) : Colors.white,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: active ? const Color(0xFF28006D) : const Color(0xFFCBC4D4),
          ),
        ),
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: active ? Colors.white : const Color(0xFF494552),
          ),
        ),
      ),
    );
  }
}
