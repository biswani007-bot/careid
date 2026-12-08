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
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                ),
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
    final policy = policyOverride ?? (routeArg is InsurancePolicy ? routeArg : MockInsuranceRepository.instance.primaryPolicy);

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
                const Icon(Icons.credit_card_off_outlined, size: 64, color: Color(0xFF757575)),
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
                  style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF494552)),
                ),
                const SizedBox(height: 24),
                ElevatedButton(
                  onPressed: () {
                    Navigator.of(context).pushReplacementNamed(AppRoutes.addInsuranceMethod);
                  },
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF3F1D8B),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                    padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                  ),
                  child: Text(
                    'Add Insurance',
                    style: GoogleFonts.plusJakartaSans(fontSize: 14, fontWeight: FontWeight.w600, color: Colors.white),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopAppBar(context),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildCardPreview(context, policy),
                    const SizedBox(height: 28),
                    _buildMainInfoCard(policy),
                    const SizedBox(height: 18),
                    _buildStatusHealthGauge(policy),
                    const SizedBox(height: 28),
                    _buildQuickActionsGrid(context, policy),
                    const SizedBox(height: 24),
                    _buildRemoveRecordAction(context, policy),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
    );
  }

  Widget _buildTopAppBar(BuildContext context) {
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
                      Navigator.of(context).pushReplacementNamed(AppRoutes.insuranceDashboard);
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                    ),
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
          Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.more_vert,
              color: Color(0xFF494552),
              size: 20,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCardPreview(BuildContext context, InsurancePolicy policy) {
    final docKey = policy.attachmentId ?? policy.documentUrl ?? policy.id;
    return FutureBuilder<Uint8List?>(
      future: docKey.isNotEmpty
          ? MockInsuranceRepository.instance.fetchAttachmentBytes(docKey)
          : Future.value(null),
      builder: (context, snapshot) {
        final realBytes = snapshot.data;
        if (realBytes != null && realBytes.isNotEmpty) {
          return GestureDetector(
            onTap: () => _showZoomableImage(context, realBytes),
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Container(
                  width: double.infinity,
                  height: 220,
                  decoration: BoxDecoration(
                    color: Colors.black,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(
                      color: const Color(0xFFCBC4D4).withOpacity(0.5),
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x1F000000),
                        blurRadius: 18,
                        offset: Offset(0, 8),
                      ),
                    ],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Stack(
                      children: [
                        Positioned.fill(
                          child: Image.memory(
                            realBytes,
                            fit: BoxFit.contain,
                          ),
                        ),
                        Positioned(
                          left: 16,
                          bottom: 16,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.65),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              policy.maskedPolicyNumber.isNotEmpty
                                  ? policy.maskedPolicyNumber
                                  : policy.policyNumber,
                              style: GoogleFonts.robotoMono(
                                fontSize: 14,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ),
                        Positioned(
                          right: 12,
                          top: 12,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                            decoration: BoxDecoration(
                              color: Colors.black.withOpacity(0.6),
                              borderRadius: BorderRadius.circular(16),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.zoom_in, color: Colors.white, size: 14),
                                const SizedBox(width: 4),
                                Text(
                                  'Tap to view',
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
                Positioned(
                  right: 20,
                  bottom: -14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    decoration: BoxDecoration(
                      color: const Color(0xFF006971),
                      borderRadius: BorderRadius.circular(9999),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x29000000),
                          blurRadius: 8,
                          offset: Offset(0, 2),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        SvgPicture.asset(
                          InsuranceAssets.verifiedBadgeCheck,
                          width: 16,
                          height: 16,
                          errorBuilder: (_, __, ___) => const Icon(
                            Icons.verified,
                            color: Colors.white,
                            size: 16,
                          ),
                        ),
                        const SizedBox(width: 6),
                        Text(
                          policy.verificationStatus.toUpperCase() == 'VERIFIED'
                              ? 'Verified Provider'
                              : 'Pending Verification',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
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

        // Render card with real extracted policy details
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Container(
              width: double.infinity,
              height: 220,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: const Color(0xFFCBC4D4).withOpacity(0.5),
                ),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1F000000),
                    blurRadius: 18,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: Container(
                        decoration: const BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topLeft,
                            end: Alignment.bottomRight,
                            colors: [Color(0xFF28006D), Color(0xFF006971)],
                          ),
                        ),
                      ),
                    ),
                    Positioned.fill(
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.bottomCenter,
                            end: Alignment.topCenter,
                            colors: [
                              Colors.black.withOpacity(0.65),
                              Colors.transparent,
                            ],
                          ),
                        ),
                      ),
                    ),
                    Positioned(
                      left: 24,
                      top: 24,
                      right: 24,
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Expanded(
                            child: Text(
                              policy.providerName.isNotEmpty ? policy.providerName.toUpperCase() : 'CAREID HEALTH ACCESS',
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w800,
                                letterSpacing: 1.2,
                                color: Colors.white,
                              ),
                            ),
                          ),
                          Text(
                            policy.insuranceType.toUpperCase(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF75F2FE),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 24,
                      bottom: 24,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (policy.memberName.isNotEmpty) ...[
                            Text(
                              policy.memberName.toUpperCase(),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 1.2,
                                color: Colors.white.withOpacity(0.85),
                              ),
                            ),
                            const SizedBox(height: 4),
                          ],
                          Text(
                            policy.maskedPolicyNumber.isNotEmpty
                                ? policy.maskedPolicyNumber
                                : policy.policyNumber,
                            style: GoogleFonts.robotoMono(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 1.2,
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            Positioned(
              right: 20,
              bottom: -14,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                decoration: BoxDecoration(
                  color: const Color(0xFF006971),
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x29000000),
                      blurRadius: 8,
                      offset: Offset(0, 2),
                    ),
                  ],
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.verifiedBadgeCheck,
                      width: 16,
                      height: 16,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.verified,
                        color: Colors.white,
                        size: 16,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      policy.verificationStatus.toUpperCase() == 'VERIFIED'
                          ? 'Verified Provider'
                          : 'Pending Verification',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildMainInfoCard(InsurancePolicy policy) {
    return Container(
      padding: const EdgeInsets.all(22),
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
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Insurance Provider',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      policy.providerName.isNotEmpty ? policy.providerName : 'Insurance Provider',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFF75F2FE),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  policy.status.toUpperCase(),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                    color: const Color(0xFF006D76),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          const Divider(height: 1, color: Color(0xFFE5EEFF)),
          const SizedBox(height: 18),
          Column(
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildDetailItem('Insurance Type', policy.insuranceType)),
                  const SizedBox(width: 12),
                  Expanded(child: _buildDetailItem('Policy Number', policy.policyNumber)),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _buildDetailItem('Expiry Date', policy.expiryDate.isNotEmpty ? policy.expiryDate : 'Not specified')),
                  const SizedBox(width: 12),
                  Expanded(child: _buildDetailItem('Deductible', policy.deductibleAnnual.isNotEmpty ? policy.deductibleAnnual : 'None on file')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailItem(String title, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
      ],
    );
  }

  Widget _buildStatusHealthGauge(InsurancePolicy policy) {
    final bool isVerified = policy.verificationStatus.toUpperCase() == 'VERIFIED';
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
                isActive ? Icons.check_circle_outline : Icons.pause_circle_outline,
                color: isActive ? const Color(0xFF006971) : const Color(0xFFBA1A1A),
                size: 24,
              ),
              const SizedBox(width: 8),
              Text(
                'Policy Status: ${policy.status.toUpperCase()}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: isActive ? const Color(0xFF006971) : const Color(0xFFBA1A1A),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            isVerified
                ? 'Insurer verification confirmed by CareID Network.'
                : 'Self-reported card uploaded. Verification is pending administrative review.',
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
                final shareText = '''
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
                  final token = res.data!['token']?.toString() ?? '';
                  final qrUrl = 'http://localhost:3001/api/v1/qr/public/$token';
                  showDialog(
                    context: context,
                    builder: (ctx) => AlertDialog(
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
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
                              border: Border.all(color: const Color(0xFFCBC4D4).withOpacity(0.5)),
                            ),
                            child: Icon(Icons.qr_code_2, size: 160, color: const Color(0xFF28006D)),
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
                            style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF757575)),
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
                      content: Text(res.errorMessage ?? 'Failed to generate insurance QR'),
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
                  final result = await InsuranceShareService.instance.downloadInsuranceCardPdf(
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

  Widget _buildRemoveRecordAction(BuildContext context, InsurancePolicy policy) {
    return Center(
      child: GestureDetector(
        onTap: () {
          showDialog(
            context: context,
            builder: (ctx) => AlertDialog(
              title: Text(
                'Remove Insurance Record',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFFBA1A1A),
                ),
              ),
              content: Text(
                'Are you sure you want to remove "${policy.providerName}" from your CareID Vault? This will delete the card record from the backend.',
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
                      final res = await MockInsuranceRepository.instance.deletePolicy(policy.id);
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
                              'Insurance record removed successfully',
                              style: GoogleFonts.plusJakartaSans(),
                            ),
                            backgroundColor: const Color(0xFF006D76),
                            behavior: SnackBarBehavior.floating,
                          ),
                        );
                        Navigator.of(context).pushReplacementNamed(
                          AppRoutes.insuranceDashboard,
                        );
                      } else {
                        if (dialogOpen) {
                          dialogOpen = false;
                          Navigator.of(context, rootNavigator: true).pop();
                        }
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(res.errorMessage ?? 'Failed to delete insurance policy'),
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
                  child: const Text(
                    'Remove',
                    style: TextStyle(color: Colors.white),
                  ),
                ),
              ],
            ),
          );
        },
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

