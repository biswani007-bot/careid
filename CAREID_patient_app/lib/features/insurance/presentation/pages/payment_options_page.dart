import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../widgets/insurance_assets.dart';

/// Screen 74: Payment Options (Figma Node 20:33152)
class PaymentOptionsPage extends StatefulWidget {
  const PaymentOptionsPage({super.key});

  @override
  State<PaymentOptionsPage> createState() => _PaymentOptionsPageState();
}

class _PaymentOptionsPageState extends State<PaymentOptionsPage> {
  int? _pendingOffersCount;
  int? _financingPlansCount;
  int? _cashFacilitiesCount;

  @override
  void initState() {
    super.initState();
    _loadPaymentOptionsSummary();
  }

  Future<void> _loadPaymentOptionsSummary() async {
    try {
      final results = await Future.wait([
        ApiClient.instance.get('/patients/treatment-offers'),
        ApiClient.instance.get('/financing/options'),
        ApiClient.instance.get('/cash-discounts/facilities'),
      ]);

      int? offersCount;
      final offersRes = results[0];
      if (offersRes.isSuccess && offersRes.data is Map) {
        final raw = offersRes.data['offers'] ?? offersRes.data['data'];
        if (raw is List) {
          offersCount = raw.where((o) {
            if (o is! Map) return false;
            final s = (o['status'] ?? '').toString().toUpperCase();
            return s == 'PENDING' || s == 'OFFERED' || s == 'SENT' || s == 'AVAILABLE';
          }).length;
        }
      } else if (offersRes.isSuccess && offersRes.data is List) {
        final raw = offersRes.data as List;
        offersCount = raw.where((o) {
          if (o is! Map) return false;
          final s = (o['status'] ?? '').toString().toUpperCase();
          return s == 'PENDING' || s == 'OFFERED' || s == 'SENT' || s == 'AVAILABLE';
        }).length;
      }

      int? plansCount;
      final finRes = results[1];
      if (finRes.isSuccess && finRes.data is Map) {
        final raw = finRes.data['plans'] ?? finRes.data['options'] ?? finRes.data['data'];
        if (raw is List) plansCount = raw.length;
      } else if (finRes.isSuccess && finRes.data is List) {
        plansCount = (finRes.data as List).length;
      }

      int? facilitiesCount;
      final cashRes = results[2];
      if (cashRes.isSuccess && cashRes.data is Map) {
        final raw = cashRes.data['facilities'] ?? cashRes.data['data'];
        if (raw is List) facilitiesCount = raw.length;
      } else if (cashRes.isSuccess && cashRes.data is List) {
        facilitiesCount = (cashRes.data as List).length;
      }

      if (!mounted) return;
      setState(() {
        _pendingOffersCount = offersCount;
        _financingPlansCount = plansCount;
        _cashFacilitiesCount = facilitiesCount;
      });
    } catch (_) {
      // Keep neutral backend-safe fallback labels on error.
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopAppBar(context),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildScreenContextRow(context),
                    const SizedBox(height: 14),
                    _buildIntroductionSection(context),
                    const SizedBox(height: 16),
                    _buildChoicesList(context),
                    const SizedBox(height: 16),
                    _buildSecurityNote(context),
                    const SizedBox(height: 24),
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
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF).withOpacity(0.95),
        border: Border(
          bottom: BorderSide(
            color: const Color(0xFF28006D).withOpacity(0.06),
            width: 1,
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Back Nav Button + Title + Badge
          Expanded(
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacementNamed(AppRoutes.treatmentOffers);
                    }
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    width: 40,
                    height: 40,
                    decoration: const BoxDecoration(
                      color: Color(0xFFEFF4FF),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(Icons.arrow_back_ios_new, size: 16, color: Color(0xFF28006D)),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    context.tr('payment_options'),
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 20,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
              ],
            ),
          ),

          // Right: Authenticated Patient Profile Avatar
          ListenableBuilder(
            listenable: DemoPatientProfileStore.instance,
            builder: (context, _) {
              final avatarUrl = DemoPatientProfileStore.instance.currentProfile.avatarAsset;
              return GestureDetector(
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
                },
                behavior: HitTestBehavior.opaque,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFF5B14B8), width: 2),
                      ),
                      child: ClipOval(
                        child: CareIDAvatarImage(
                          avatarUrl: avatarUrl,
                          width: 36,
                          height: 36,
                        ),
                      ),
                    ),
                    Positioned(
                      right: 0,
                      bottom: 0,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: const Color(0xFF22C55E),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 2),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildScreenContextRow(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              context.tr('treatment_and_finance'),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.bold,
                color: const Color(0xFF28006D),
              ),
            ),
            Text(
              context.tr('payment_options_lower'),
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.normal,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFFDCE9FF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            children: [
              SvgPicture.asset(
                InsuranceAssets.shieldCheck,
                width: 13,
                height: 13,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF00696B),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 5),
              Text(
                context.tr('secure_badge'),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 10,
                  fontWeight: FontWeight.bold,
                  color: const Color(0xFF00696B),
                  letterSpacing: 0.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIntroductionSection(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          context.tr('choose_what_works'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF00696B),
            letterSpacing: 0.7,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          context.tr('manage_care_costs_title'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: const Color(0xFF0B1C30),
            letterSpacing: -0.3,
          ),
        ),
        const SizedBox(height: 5),
        Text(
          context.tr('compare_offers_subtitle'),
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF494552),
          ),
        ),
      ],
    );
  }

  Widget _buildChoicesList(BuildContext context) {
    final offersBadge = _pendingOffersCount == null
        ? context.tr('no_pending_offers')
        : (_pendingOffersCount! > 0
            ? '$_pendingOffersCount ${_pendingOffersCount == 1 ? context.tr('offers_ready_singular') : context.tr('offers_ready_plural')}'
            : context.tr('no_pending_offers'));

    final financingBadge = (_financingPlansCount != null && _financingPlansCount! > 0)
        ? '$_financingPlansCount ${context.tr('plans_available')}'
        : context.tr('check_eligibility');

    final cashBadge = (_cashFacilitiesCount != null && _cashFacilitiesCount! > 0)
        ? '$_cashFacilitiesCount ${context.tr('verified_facilities')}'
        : context.tr('facility_discounts');

    return Column(
      children: [
        _buildChoiceCard(
          context: context,
          iconBgColor: const Color(0xFFFFDAD6),
          iconAsset: InsuranceAssets.tagOffer,
          iconColor: const Color(0xFFBA1A1A),
          title: context.tr('explore_treatment_offers'),
          description: context.tr('explore_treatment_offers_desc'),
          badgeText: offersBadge,
          badgeTextColor: const Color(0xFF28006D),
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.treatmentOffers);
          },
        ),
        const SizedBox(height: 12),
        _buildChoiceCard(
          context: context,
          iconBgColor: const Color(0xFF56F5F8),
          iconAsset: InsuranceAssets.creditCard,
          iconColor: const Color(0xFF00696B),
          title: context.tr('explore_financing_options'),
          description: context.tr('explore_financing_options_desc'),
          badgeText: financingBadge,
          badgeTextColor: const Color(0xFF00696B),
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.financingOptionDetails);
          },
        ),
        const SizedBox(height: 12),
        _buildChoiceCard(
          context: context,
          iconBgColor: const Color(0xFFDCE9FF),
          iconAsset: InsuranceAssets.badgeDollarSign,
          iconColor: const Color(0xFF28006D),
          title: context.tr('explore_cash_discount_options'),
          description: context.tr('explore_cash_discount_options_desc'),
          badgeText: cashBadge,
          badgeTextColor: const Color(0xFF00696B),
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.cashDiscountOptions);
          },
        ),
      ],
    );
  }

  Widget _buildChoiceCard({
    required BuildContext context,
    required Color iconBgColor,
    required String iconAsset,
    required Color iconColor,
    required String title,
    required String description,
    required String badgeText,
    required Color badgeTextColor,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.04),
              blurRadius: 6,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: iconBgColor,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Center(
                child: SvgPicture.asset(
                  iconAsset,
                  width: 22,
                  height: 22,
                  colorFilter: ColorFilter.mode(
                    iconColor,
                    BlendMode.srcIn,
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
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.bold,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      height: 1.4,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF4FF),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          badgeText,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: badgeTextColor,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ),
                      Container(
                        width: 30,
                        height: 30,
                        decoration: const BoxDecoration(
                          color: Color(0xFFEFF4FF),
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            InsuranceAssets.arrowRight,
                            width: 14,
                            height: 14,
                            colorFilter: const ColorFilter.mode(
                              Color(0xFF28006D),
                              BlendMode.srcIn,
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

  Widget _buildSecurityNote(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        SvgPicture.asset(
          InsuranceAssets.lockKeyhole,
          width: 12,
          height: 12,
          colorFilter: const ColorFilter.mode(
            Color(0xFF494552),
            BlendMode.srcIn,
          ),
        ),
        const SizedBox(width: 7),
        Flexible(
          child: Text(
            context.tr('payment_options_security_note'),
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              color: const Color(0xFF494552),
            ),
          ),
        ),
      ],
    );
  }
}

