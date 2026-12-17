import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/mock_insurance_repository.dart';
import '../../domain/models/insurance_models.dart';
import '../widgets/insurance_assets.dart';

/// Screen 1: Insurance Dashboard (`20:20059`)
class InsuranceDashboardPage extends StatefulWidget {
  const InsuranceDashboardPage({super.key});

  @override
  State<InsuranceDashboardPage> createState() => _InsuranceDashboardPageState();
}

class _InsuranceDashboardPageState extends State<InsuranceDashboardPage> {
  final _repo = MockInsuranceRepository.instance;
  late bool _isLoading;

  @override
  void initState() {
    super.initState();
    _isLoading = !_repo.isTestMode;
    if (!_repo.isTestMode) {
      _syncInsurance();
    }
  }

  Future<void> _syncInsurance() async {
    setState(() => _isLoading = true);
    await _repo.syncWithBackend();
    if (mounted) {
      setState(() => _isLoading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final policy = _repo.primaryPolicy;
    final allPolicies = _repo.allPolicies;
    final activities = _repo.activities;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildTopAppBar(context),
            Expanded(
              child: _isLoading && allPolicies.isEmpty
                  ? const Center(
                      child: CircularProgressIndicator(
                        color: Color(0xFF3F1D8B),
                      ),
                    )
                  : Column(
                      children: [
                        if (_isLoading)
                          const LinearProgressIndicator(
                            minHeight: 2,
                            color: Color(0xFF3F1D8B),
                            backgroundColor: Color(0xFFE8DDFF),
                          ),
                        Expanded(
                          child: RefreshIndicator(
                            onRefresh: _syncInsurance,
                            color: const Color(0xFF3F1D8B),
                            child: SingleChildScrollView(
                              physics: const AlwaysScrollableScrollPhysics(
                                parent: BouncingScrollPhysics(),
                              ),
                              padding: const EdgeInsets.fromLTRB(
                                16,
                                16,
                                16,
                                100,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if (allPolicies.isNotEmpty) ...[
                                    for (final p in allPolicies) ...[
                                      _buildPrimaryHealthCard(context, p),
                                      const SizedBox(height: 16),
                                    ],
                                    _buildSecondaryPlanCard(context),
                                    if (policy != null &&
                                        policy.totalBenefitsMax > 0) ...[
                                      const SizedBox(height: 16),
                                      _buildTotalBenefitsGauge(policy),
                                    ],
                                  ] else if (policy != null) ...[
                                    _buildPrimaryHealthCard(context, policy),
                                    const SizedBox(height: 16),
                                    _buildSecondaryPlanCard(context),
                                    if (policy.totalBenefitsMax > 0) ...[
                                      const SizedBox(height: 16),
                                      _buildTotalBenefitsGauge(policy),
                                    ],
                                  ] else if (_repo.lastError != null &&
                                      allPolicies.isEmpty) ...[
                                    _buildErrorBanner(
                                      context,
                                      _repo.lastError!,
                                    ),
                                  ] else ...[
                                    _buildEmptyStateCard(context),
                                  ],
                                  const SizedBox(height: 32),
                                  _buildQuickActionsGrid(context),
                                  if (activities.isNotEmpty) ...[
                                    const SizedBox(height: 32),
                                    _buildRecentActivitySection(activities),
                                  ],
                                  if (policy != null) ...[
                                    const SizedBox(height: 24),
                                    _buildCoverageSummaryCard(context, policy),
                                  ],
                                ],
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
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
    );
  }

  Widget _buildErrorBanner(BuildContext context, String error) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFFECACA)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 56,
            height: 56,
            decoration: const BoxDecoration(
              color: Color(0xFFFEE2E2),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.error_outline,
              color: Color(0xFFBA1A1A),
              size: 28,
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Unable to Load Insurance',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            error,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.4,
              color: const Color(0xFF7F1D1D),
            ),
          ),
          const SizedBox(height: 18),
          ElevatedButton.icon(
            onPressed: _syncInsurance,
            icon: const Icon(Icons.refresh, color: Colors.white, size: 18),
            label: Text(
              'Retry',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3F1D8B),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEmptyStateCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFE5E7EB)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A000000),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            decoration: const BoxDecoration(
              color: Color(0xFFF3E8FF),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.health_and_safety_outlined,
              color: Color(0xFF3F1D8B),
              size: 32,
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Insurance Added Yet',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Add your health insurance card to verify coverage, unlock direct billing, and view treatment plans.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              height: 1.4,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 20),
          ElevatedButton.icon(
            onPressed: () {
              Navigator.of(context).pushNamed(AppRoutes.addInsuranceMethod);
            },
            icon: const Icon(Icons.add, color: Colors.white, size: 18),
            label: Text(
              'Add Insurance Card',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: Colors.white,
              ),
            ),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF3F1D8B),
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
          ),
        ],
      ),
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
              mainAxisSize: MainAxisSize.min,
              children: [
                GestureDetector(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context)
                          .pushReplacementNamed(AppRoutes.home);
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
                    context.tr('nav_insurance'),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 6),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 18,
                  fit: BoxFit.contain,
                ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const CareIDNotificationButton(),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE8DDFF),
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
    );
  }

  Future<void> _confirmAndDeleteInsuranceCard(
    BuildContext context,
    InsurancePolicy policy,
  ) async {
    final confirmed = await showDialog<bool>(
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
          'Are you sure you want to delete "${policy.providerName}" (${policy.maskedPolicyNumber})? This will remove the card from your active insurance list.',
          style: GoogleFonts.plusJakartaSans(fontSize: 14),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.of(ctx).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFFBA1A1A),
            ),
            child: const Text('Delete', style: TextStyle(color: Colors.white)),
          ),
        ],
      ),
    );
    if (confirmed != true || !context.mounted) return;

    bool loadingOpen = true;
    showDialog(
      context: context,
      barrierDismissible: false,
      builder: (_) => const Center(
        child: CircularProgressIndicator(color: Color(0xFFBA1A1A)),
      ),
    ).then((_) => loadingOpen = false);

    try {
      final res = await _repo.deletePolicy(policy.id);
      if (!context.mounted) return;
      if (loadingOpen) {
        loadingOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
      if (res.isSuccess) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Insurance card deleted',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: const Color(0xFF006D76),
            behavior: SnackBarBehavior.floating,
          ),
        );
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              res.errorMessage ?? 'Failed to delete insurance card',
              style: GoogleFonts.plusJakartaSans(),
            ),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (context.mounted && loadingOpen) {
        loadingOpen = false;
        Navigator.of(context, rootNavigator: true).pop();
      }
    }
  }

  Widget _buildPrimaryHealthCard(BuildContext context, InsurancePolicy policy) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context)
            .pushNamed(AppRoutes.insuranceCardDetails, arguments: policy);
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF28006D), Color(0xFF006971)],
            begin: Alignment(-0.8, -0.6),
            end: Alignment(0.8, 0.6),
          ),
          borderRadius: BorderRadius.circular(24),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3328006D),
              blurRadius: 30,
              offset: Offset(0, 15),
            ),
          ],
        ),
        child: Stack(
          children: [
            // Watermark pattern
            Positioned(
              right: -20,
              bottom: -20,
              child: Opacity(
                opacity: 0.15,
                child: Image.asset(
                  InsuranceAssets.watermarkUnion1,
                  width: 260,
                  height: 260,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 22),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Top row: Status pill + Insurance Type + Trash Icon
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.18),
                          borderRadius: BorderRadius.circular(9999),
                          border: Border.all(
                            color: Colors.white.withOpacity(0.28),
                            width: 1,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFF58D8E4),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              (policy.isVerified &&
                                      policy.status.toUpperCase() == 'ACTIVE')
                                  ? 'ACTIVE'
                                  : (policy.verificationStatus.trim().toUpperCase() == 'PENDING'
                                      ? 'PENDING VERIFICATION'
                                      : policy.policyVerificationLabel.toUpperCase()),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (policy.insuranceType.trim().isNotEmpty) ...[
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF58D8E4).withOpacity(0.16),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            policy.insuranceType.trim(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF9BF5FF),
                            ),
                          ),
                        ),
                      ],
                      const Spacer(),
                      IconButton(
                        icon: const Icon(
                          Icons.delete_outline,
                          color: Colors.white,
                          size: 21,
                        ),
                        padding: EdgeInsets.zero,
                        constraints: const BoxConstraints(
                          minWidth: 40,
                          minHeight: 40,
                        ),
                        tooltip: 'Delete Insurance Card',
                        onPressed: () =>
                            _confirmAndDeleteInsuranceCard(context, policy),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    policy.providerName.trim().isNotEmpty
                        ? policy.providerName.trim()
                        : 'Insurance Provider',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 19,
                      fontWeight: FontWeight.w700,
                      height: 1.2,
                      letterSpacing: -0.3,
                      color: Colors.white,
                    ),
                  ),
                  if (policy.memberName.trim().isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      policy.memberName.trim(),
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: Colors.white.withOpacity(0.88),
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                  const SizedBox(height: 22),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        flex: 3,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Policy Number',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.white.withOpacity(0.68),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              policy.policyNumber.trim().isNotEmpty
                                  ? policy.policyNumber.trim()
                                  : 'Not specified',
                              style: GoogleFonts.robotoMono(
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.4,
                                color: Colors.white,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        flex: 2,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              'Expiry Date',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                color: Colors.white.withOpacity(0.68),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              policy.expiryDate.trim().isNotEmpty
                                  ? policy.expiryDate.trim()
                                  : 'Not specified',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            if (policy.ocrStatus != null &&
                                policy.ocrStatus!.trim().isNotEmpty)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 5,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.white.withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Text(
                                  'Document OCR: ${policy.ocrStatusLabel}',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      const Icon(
                        Icons.arrow_forward_ios_rounded,
                        color: Colors.white70,
                        size: 14,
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

  Widget _buildSecondaryPlanCard(BuildContext context) {
    return GestureDetector(
      onTap: () {
        Navigator.of(context).pushNamed(AppRoutes.addInsuranceMethod);
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white.withOpacity(0.85),
          borderRadius: BorderRadius.circular(24),
          border: Border.all(color: const Color(0xFFCBC4D4), width: 1.5),
        ),
        child: Column(
          children: [
            Container(
              width: 56,
              height: 56,
              decoration: BoxDecoration(
                color: const Color(0xFFE5EEFF),
                borderRadius: BorderRadius.circular(16),
              ),
              child: Center(
                child: SvgPicture.asset(
                  InsuranceAssets.addSecondaryPlan,
                  width: 24,
                  height: 24,
                  errorBuilder: (_, __, ___) =>
                      const Icon(Icons.add, color: Color(0xFF28006D), size: 28),
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Secondary Plan',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Connect supplementary or vision\ninsurance plans',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                height: 1.4,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTotalBenefitsGauge(InsurancePolicy policy) {
    final maxBenefits = policy.totalBenefitsMax > 0
        ? policy.totalBenefitsMax
        : 1.0;
    final percent = (policy.totalBenefitsUsed / maxBenefits).clamp(0.0, 1.0);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: const Color(0xFF75F2FE),
        borderRadius: BorderRadius.circular(24),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A006971),
            blurRadius: 15,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Total Benefits Used',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF006D76).withOpacity(0.85),
                  ),
                ),
                const SizedBox(height: 4),
                FittedBox(
                  fit: BoxFit.scaleDown,
                  alignment: Alignment.centerLeft,
                  child: Text(
                    '\$${policy.totalBenefitsUsed.toStringAsFixed(0)} / \$${policy.totalBenefitsMax.toStringAsFixed(0)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w800,
                      color: const Color(0xFF006D76),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 48,
            height: 48,
            child: Stack(
              fit: StackFit.expand,
              children: [
                CircularProgressIndicator(
                  value: percent,
                  strokeWidth: 4.5,
                  backgroundColor: const Color(0xFF006D76).withOpacity(0.2),
                  valueColor: const AlwaysStoppedAnimation<Color>(
                    Color(0xFF006D76),
                  ),
                ),
                Center(
                  child: Text(
                    '${(percent * 100).toInt()}%',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF006D76),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildQuickActionsGrid(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Quick Actions',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 14),
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 14,
          crossAxisSpacing: 14,
          childAspectRatio: MediaQuery.textScalerOf(context).scale(1.0) >= 1.4
              ? 1.12
              : 1.45,
          children: [
            // 1. Add Insurance (Gradient Primary)
            GestureDetector(
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.addInsuranceMethod);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  ),
                  borderRadius: BorderRadius.circular(24),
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
                      InsuranceAssets.quickAddInsurance,
                      width: 26,
                      height: 22,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.add_card,
                        color: Colors.white,
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Add Insurance',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 2. Share Digital ID
            GestureDetector(
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.qrDashboard);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.quickShareDigitalId,
                      width: 24,
                      height: 24,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.share_outlined,
                        color: Color(0xFF28006D),
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Share Digital ID',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 3. Treatment Financing
            GestureDetector(
              onTap: () {
                Navigator.of(context)
                    .pushNamed(AppRoutes.insuranceFinancingHub);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    SvgPicture.asset(
                      InsuranceAssets.quickClaimHistory,
                      width: 22,
                      height: 24,
                      errorBuilder: (_, __, ___) => const Icon(
                        Icons.history_edu_outlined,
                        color: Color(0xFF28006D),
                        size: 24,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Treatment Financing',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // 4. Offer and Treatment History
            GestureDetector(
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.offerStatusHistory);
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(
                      Icons.receipt_long_rounded,
                      color: Color(0xFF28006D),
                      size: 24,
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Offer and Treatment History',
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13.5,
                        height: 1.2,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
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

  Widget _buildRecentActivitySection(List<InsuranceActivityItem> activities) {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Recent Activity',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ),
            GestureDetector(
              onTap: () {
                Navigator.of(context)
                    .pushNamed(AppRoutes.insuranceFinancingHub);
              },
              child: Text(
                'View All',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF28006D),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: const Color(0xFFCBC4D4).withOpacity(0.6)),
          ),
          child: Column(
            children: [
              for (int i = 0; i < activities.length; i++) ...[
                _buildActivityRow(activities[i]),
                if (i < activities.length - 1)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: const Color(0xFFCBC4D4).withOpacity(0.4),
                  ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildActivityRow(InsuranceActivityItem item) {
    Color iconBg = const Color(0xFF75F2FE);
    String iconSvg = InsuranceAssets.actPolicyVerified;
    if (item.type == 'claim') {
      iconBg = const Color(0xFF3F1D8B);
      iconSvg = InsuranceAssets.actClaimSubmitted;
    } else if (item.type == 'updated') {
      iconBg = const Color(0xFFD3E4FE);
      iconSvg = InsuranceAssets.actDetailsUpdated;
    }

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(color: iconBg, shape: BoxShape.circle),
            child: Center(
              child: SvgPicture.asset(
                iconSvg,
                width: 20,
                height: 20,
                errorBuilder: (_, __, ___) => Icon(
                  item.type == 'claim'
                      ? Icons.receipt_long
                      : item.type == 'updated'
                      ? Icons.edit
                      : Icons.verified,
                  color: item.type == 'claim'
                      ? Colors.white
                      : const Color(0xFF006D76),
                  size: 20,
                ),
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  item.description,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Text(
            item.timestamp,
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

  Widget _buildCoverageSummaryCard(
    BuildContext context,
    InsurancePolicy policy,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: const Color(0xFFDCE9FF),
        borderRadius: BorderRadius.circular(24),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Coverage Summary',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'You are currently covered for ${policy.inpatientCoveragePercent}% of inpatient services and ${policy.prescriptionCoveragePercent}% of pharmacy prescriptions.',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              height: 1.4,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 24),
          // Inpatient Care Progress
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Inpatient Care',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              Text(
                '${policy.inpatientCoveragePercent}%',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: LinearProgressIndicator(
              value: policy.inpatientCoveragePercent / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFD3E4FE),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF28006D),
              ),
            ),
          ),
          const SizedBox(height: 18),
          // Prescriptions Progress
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Prescriptions',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
              Text(
                '${policy.prescriptionCoveragePercent}%',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(9999),
            child: LinearProgressIndicator(
              value: policy.prescriptionCoveragePercent / 100,
              minHeight: 8,
              backgroundColor: const Color(0xFFD3E4FE),
              valueColor: const AlwaysStoppedAnimation<Color>(
                Color(0xFF006971),
              ),
            ),
          ),
          const SizedBox(height: 28),
          GestureDetector(
            onTap: () {
              Navigator.of(context).pushNamed(AppRoutes.doctors);
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    blurRadius: 4,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Center(
                child: Text(
                  'Explore Network Providers',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
