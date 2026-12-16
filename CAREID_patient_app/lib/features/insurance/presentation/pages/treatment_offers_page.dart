import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/financing_api_service.dart';
import '../../data/mock_insurance_repository.dart';
import '../../data/treatment_offer_api_service.dart';
import '../../domain/models/insurance_models.dart';
import '../widgets/insurance_assets.dart';

class TreatmentOffersPage extends StatefulWidget {
  final List<PatientTreatmentOffer>? initialOffersForTesting;

  const TreatmentOffersPage({
    super.key,
    this.initialOffersForTesting,
  });

  @override
  State<TreatmentOffersPage> createState() => _TreatmentOffersPageState();
}

class _TreatmentOffersPageState extends State<TreatmentOffersPage> {
  String _selectedFilter = 'All';
  bool _isLoading = false;
  String? _loadError;
  List<PatientTreatmentOffer> _liveOffers = [];
  Map<String, FinancingApplicationItem> _financingByOfferId = {};

  bool get _useMockMode =>
      widget.initialOffersForTesting == null &&
      (DemoPatientProfileStore.instance.isTestMode ||
          MockInsuranceRepository.instance.isTestMode);

  @override
  void initState() {
    super.initState();
    if (widget.initialOffersForTesting != null) {
      _liveOffers = List<PatientTreatmentOffer>.from(
        widget.initialOffersForTesting!,
      );
    } else {
      _loadOffers();
    }
  }

  Future<void> _loadOffers() async {
    if (widget.initialOffersForTesting != null) return;
    if (_useMockMode) return;
    setState(() {
      _isLoading = true;
      _loadError = null;
    });
    try {
      final offers = await TreatmentOfferApiService.instance.getOffers();
      Map<String, FinancingApplicationItem> financingMap = {};
      try {
        final apps =
            await FinancingApiService.instance.getMyFinancingApplications();
        for (final app in apps) {
          final oid = app.treatmentOfferId;
          if (oid != null && oid.isNotEmpty) {
            financingMap[oid] = app;
          }
        }
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _liveOffers = offers;
        _financingByOfferId = financingMap;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadError = e.toString().replaceFirst('Exception: ', '');
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final mockOffers = MockInsuranceRepository.instance.treatmentOffers;
    final filteredMockOffers = _selectedFilter == 'All'
        ? mockOffers
        : mockOffers
            .where((o) =>
                o.status.toLowerCase() == _selectedFilter.toLowerCase())
            .toList();

    final filteredLiveOffers = _selectedFilter == 'All'
        ? _liveOffers
        : _liveOffers
            .where((o) =>
                o.normalizedFilterStatus.toLowerCase() ==
                _selectedFilter.toLowerCase())
            .toList();

    final isEmpty = _useMockMode
        ? filteredMockOffers.isEmpty
        : filteredLiveOffers.isEmpty;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopAppBar(context),
            Expanded(
              child: RefreshIndicator(
                color: const Color(0xFF28006D),
                onRefresh: _loadOffers,
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(
                    parent: BouncingScrollPhysics(),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16.0,
                    vertical: 8.0,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildHeader(context),
                      const SizedBox(height: 16),
                      _buildEstimatedSavingsBanner(context),
                      const SizedBox(height: 16),
                      _buildFilterTabs(context),
                      const SizedBox(height: 16),
                      if (_isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(
                            child: CircularProgressIndicator(
                              color: Color(0xFF28006D),
                            ),
                          ),
                        )
                      else if (_loadError != null && !_useMockMode)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: const Color(0xFFFEF2F2),
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: const Color(0xFFFCA5A5),
                            ),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(
                                  _loadError!,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: const Color(0xFFB91C1C),
                                  ),
                                ),
                              ),
                              TextButton(
                                onPressed: _loadOffers,
                                child: const Text('Retry'),
                              ),
                            ],
                          ),
                        )
                      else if (isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 40.0),
                          child: Center(
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.local_offer_outlined,
                                  size: 40,
                                  color: Color(0xFF7A7583),
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No active treatment offers found',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Doctor-issued treatment offers and discounts will appear here.',
                                  textAlign: TextAlign.center,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    color: const Color(0xFF7A7583),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                      else if (_useMockMode)
                        ...filteredMockOffers.map(
                          (offer) => Padding(
                            padding: const EdgeInsets.only(bottom: 16.0),
                            child: _buildOfferCard(context, offer),
                          ),
                        )
                      else
                        ...filteredLiveOffers.map(
                          (offer) => Padding(
                            padding: const EdgeInsets.only(bottom: 16.0),
                            child: _buildLiveOfferCard(context, offer),
                          ),
                        ),
                      const SizedBox(height: 24),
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
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Left: Back Nav Button + Title + Badge
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                InkWell(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacementNamed(AppRoutes.insuranceDashboard);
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
                    'Treatment Offers',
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
                  behavior: HitTestBehavior.opaque,
                  child: Stack(
                    clipBehavior: Clip.none,
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF3F1D8B), width: 2),
                        ),
                        child: ClipOval(
                          child: ListenableBuilder(
                            listenable: DemoPatientProfileStore.instance,
                            builder: (context, _) => CareIDAvatarImage(
                              avatarUrl: DemoPatientProfileStore.instance.currentProfile.avatarAsset,
                              width: 36,
                              height: 36,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        bottom: 0,
                        right: 0,
                        child: Container(
                          width: 12,
                          height: 12,
                          decoration: BoxDecoration(
                            color: const Color(0xFF22C55E),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                        ),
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

  Widget _buildHeader(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Flexible(
                    child: Text(
                      'Treatment Offers',
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w700,
                        fontSize: 22,
                        color: const Color(0xFF28006D),
                        letterSpacing: -0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                    decoration: BoxDecoration(
                      color: const Color(0xFF5AF8FB),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      'LIVE',
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w800,
                        fontSize: 10,
                        color: const Color(0xFF002020),
                        letterSpacing: 0.3,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'Personalized clinical savings & financing',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w400,
                  fontSize: 13,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.offerStatusHistory);
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFE5EEFF),
              borderRadius: BorderRadius.circular(9999),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.04),
                  blurRadius: 2,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.history, size: 16, color: Color(0xFF28006D)),
                const SizedBox(width: 4),
                Text(
                  'History',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w700,
                    fontSize: 12,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEstimatedSavingsBanner(BuildContext context) {
    final double totalSavings;
    if (_useMockMode) {
      totalSavings = MockInsuranceRepository.instance.treatmentOffers.fold<double>(
        0.0,
        (sum, o) => sum + (o.originalAmount > o.amount ? o.originalAmount - o.amount : 0.0),
      );
    } else {
      totalSavings = _liveOffers.fold<double>(
        0.0,
        (sum, o) => sum + o.discountAmount,
      );
    }
    final currency = _liveOffers.isNotEmpty ? _liveOffers.first.currency : 'USD';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF3F1D8B), Color(0xFF28006D)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withOpacity(0.2),
            blurRadius: 10,
            offset: const Offset(0, 4),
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
                'ESTIMATED TOTAL SAVINGS',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w600,
                  fontSize: 12,
                  color: const Color(0xFFAB8EFD),
                  letterSpacing: 0.5,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _useMockMode
                    ? '\$${totalSavings.toStringAsFixed(2)}'
                    : '$currency ${totalSavings.toStringAsFixed(2)}',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 26,
                  color: Colors.white,
                  letterSpacing: -0.5,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                  'Across active clinic proposals',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w400,
                    fontSize: 12,
                    color: const Color(0xFFD3E4FE),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: Colors.white.withOpacity(0.15),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Center(
              child: Icon(Icons.savings_outlined, color: Color(0xFF56F5F8), size: 26),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterTabs(BuildContext context) {
    final int allCount;
    final int pendingCount;
    final int acceptedCount;
    final int declinedCount;
    if (_useMockMode) {
      final list = MockInsuranceRepository.instance.treatmentOffers;
      allCount = list.length;
      pendingCount = list.where((o) => o.status.toLowerCase() == 'pending').length;
      acceptedCount = list.where((o) => o.status.toLowerCase() == 'accepted').length;
      declinedCount = list.where((o) => o.status.toLowerCase() == 'declined').length;
    } else {
      allCount = _liveOffers.length;
      pendingCount = _liveOffers.where((o) => o.normalizedFilterStatus == 'Pending').length;
      acceptedCount = _liveOffers.where((o) => o.normalizedFilterStatus == 'Accepted').length;
      declinedCount = _liveOffers.where((o) => o.normalizedFilterStatus == 'Declined').length;
    }

    final filters = [
      {'name': 'All', 'count': '$allCount'},
      {'name': 'Pending', 'count': '$pendingCount'},
      {'name': 'Accepted', 'count': '$acceptedCount'},
      {'name': 'Declined', 'count': '$declinedCount'},
    ];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: filters.map((f) {
          final isSelected = _selectedFilter.toLowerCase() == f['name']!.toLowerCase();
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: InkWell(
              onTap: () {
                setState(() {
                  _selectedFilter = f['name']!;
                });
              },
              borderRadius: BorderRadius.circular(9999),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF28006D) : const Color(0xFFE5EEFF),
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: const Color(0xFF28006D).withOpacity(0.2),
                            blurRadius: 4,
                            offset: const Offset(0, 2),
                          ),
                        ]
                      : null,
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      f['name']!,
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                        color: isSelected ? Colors.white : const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      width: 20,
                      height: 20,
                      decoration: BoxDecoration(
                        color: isSelected
                            ? Colors.white.withOpacity(0.25)
                            : (f['name'] == 'Pending'
                                ? const Color(0xFFFFDBC9)
                                : (f['name'] == 'Accepted' ? const Color(0xFF00696B) : const Color(0xFFD3E4FE))),
                        shape: BoxShape.circle,
                      ),
                      child: Center(
                        child: Text(
                          f['count']!,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 11,
                            color: isSelected
                                ? Colors.white
                                : (f['name'] == 'Pending'
                                    ? const Color(0xFF71360D)
                                    : (f['name'] == 'Accepted' ? Colors.white : const Color(0xFF494552))),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildLiveOfferCard(BuildContext context, PatientTreatmentOffer offer) {
    final isAccepted = offer.isAccepted;
    final isDeclined = offer.isDeclined;
    final isExpired = offer.isExpired;
    final cur = offer.currency;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF4FF),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: const Icon(
                          Icons.medical_services_outlined,
                          size: 18,
                          color: Color(0xFF28006D),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              offer.offerNumber,
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w700,
                                fontSize: 13,
                                color: const Color(0xFF28006D),
                              ),
                            ),
                            Text(
                              offer.facilityName,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: GoogleFonts.plusJakartaSans(
                                fontWeight: FontWeight.w400,
                                fontSize: 12,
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
                _buildLiveStatusPill(offer),
              ],
            ),
            const SizedBox(height: 12),
            Text(
              offer.procedureCode.isNotEmpty
                  ? '${offer.procedureName} (${offer.procedureCode})'
                  : offer.procedureName,
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: const Color(0xFF0B1C30),
                height: 1.3,
              ),
            ),
            const SizedBox(height: 6),
            Row(
              children: [
                const Icon(
                  Icons.person_outline_rounded,
                  size: 16,
                  color: Color(0xFF28006D),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'Issued by ${offer.doctorName}',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w500,
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          offer.discountPercent > 0
                              ? '${offer.discountPercent.toStringAsFixed(0)}% Clinic Discount (-$cur ${offer.discountAmount.toStringAsFixed(2)})'
                              : (offer.discountAmount > 0
                                  ? 'Clinic Discount (-$cur ${offer.discountAmount.toStringAsFixed(2)})'
                                  : offer.selectedPaymentOptionLabel),
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 12.5,
                            color: const Color(0xFF00696B),
                          ),
                        ),
                      ),
                      if (offer.grossEstimate > offer.netPayable) ...[
                        const SizedBox(width: 8),
                        Text(
                          '$cur ${offer.grossEstimate.toStringAsFixed(2)}',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w400,
                            fontSize: 12,
                            color: const Color(0xFF7A7583),
                            decoration: TextDecoration.lineThrough,
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Expanded(
                        child: Text(
                          'Final Patient Responsibility',
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w600,
                            fontSize: 13,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '$cur ${offer.netPayable.toStringAsFixed(2)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 22,
                          color: isAccepted
                              ? const Color(0xFF00696B)
                              : const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Row(
                    children: [
                      Icon(
                        Icons.event_outlined,
                        size: 14,
                        color: isAccepted
                            ? const Color(0xFF00696B)
                            : (isDeclined || isExpired
                                ? const Color(0xFFBA1A1A)
                                : const Color(0xFF5D2700)),
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          isAccepted
                              ? 'Accepted'
                              : (isDeclined
                                  ? 'Declined'
                                  : (isExpired
                                      ? 'Expired ${offer.formattedValidUntil}'
                                      : 'Valid until ${offer.formattedValidUntil}')),
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w500,
                            fontSize: 12,
                            color: isAccepted
                                ? const Color(0xFF00696B)
                                : (isDeclined || isExpired
                                    ? const Color(0xFFBA1A1A)
                                    : const Color(0xFF5D2700)),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    offer.selectedPaymentOptionLabel,
                    textAlign: TextAlign.right,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w600,
                      fontSize: 11,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
              ],
            ),
            if (isAccepted && offer.financingEligible) ...[
              const SizedBox(height: 8),
              _buildFinancingStatusBadge(_financingByOfferId[offer.id]),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: offer.canRespond
                  ? ElevatedButton(
                      onPressed: () async {
                        await Navigator.pushNamed(
                          context,
                          AppRoutes.treatmentOfferDetails,
                          arguments: {'offerId': offer.id, 'offer': offer},
                        );
                        if (mounted) _loadOffers();
                      },
                      style: ElevatedButton.styleFrom(
                        padding: EdgeInsets.zero,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(9999),
                        ),
                      ),
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: const LinearGradient(
                            colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                          ),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Container(
                          alignment: Alignment.center,
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Text(
                                'Review Offer',
                                style: GoogleFonts.plusJakartaSans(
                                  fontWeight: FontWeight.w700,
                                  fontSize: 14,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 8),
                              const Icon(
                                Icons.arrow_forward,
                                size: 16,
                                color: Colors.white,
                              ),
                            ],
                          ),
                        ),
                      ),
                    )
                  : OutlinedButton(
                      onPressed: () async {
                        await Navigator.pushNamed(
                          context,
                          AppRoutes.treatmentOfferDetails,
                          arguments: {'offerId': offer.id, 'offer': offer},
                        );
                        if (mounted) _loadOffers();
                      },
                      style: OutlinedButton.styleFrom(
                        backgroundColor: const Color(0xFFE5EEFF),
                        side: BorderSide.none,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                      child: Text(
                        'View Offer Details',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 14,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFinancingStatusBadge(FinancingApplicationItem? app) {
    final label = app != null ? app.displayStatusLabel : 'Not Applied';
    Color bg;
    Color fg;
    switch (label) {
      case 'Approved':
        bg = const Color(0xFFECFDF5);
        fg = const Color(0xFF047857);
        break;
      case 'Under Review':
        bg = const Color(0xFFEFF6FF);
        fg = const Color(0xFF1D4ED8);
        break;
      case 'Submitted':
        bg = const Color(0xFFFFFBEB);
        fg = const Color(0xFFB45309);
        break;
      case 'Rejected':
        bg = const Color(0xFFFEF2F2);
        fg = const Color(0xFFB91C1C);
        break;
      default:
        bg = const Color(0xFFF3F4F6);
        fg = const Color(0xFF4B5563);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        'Financing: $label',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildLiveStatusPill(PatientTreatmentOffer offer) {
    if (offer.isAccepted) {
      return _buildStatusPill('Accepted');
    }
    if (offer.isDeclined) {
      return _buildStatusPill('Declined');
    }
    if (offer.isExpired) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFFDAD6),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Text(
          'EXPIRED',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 11,
            color: const Color(0xFF93000A),
            letterSpacing: 0.5,
          ),
        ),
      );
    }
    return _buildStatusPill('Pending');
  }

  Widget _buildOfferCard(BuildContext context, TreatmentOfferItem offer) {
    final isAccepted = offer.status == 'Accepted';
    final isDeclined = offer.status == 'Declined';

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withOpacity(0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Top category & status pill
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        offer.category.contains('Dental')
                            ? Icons.medical_services_outlined
                            : (offer.category.contains('Ophthalmology')
                                ? Icons.visibility_outlined
                                : (offer.category.contains('Pathology')
                                    ? Icons.biotech_outlined
                                    : Icons.favorite_border)),
                        size: 18,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          offer.category,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w700,
                            fontSize: 14,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                        Text(
                          offer.subtitle,
                          style: GoogleFonts.plusJakartaSans(
                            fontWeight: FontWeight.w400,
                            fontSize: 12,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                _buildStatusPill(offer.status),
              ],
            ),
            const SizedBox(height: 12),
            // Title
            Text(
              offer.title,
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 16,
                color: const Color(0xFF0B1C30),
                height: 1.3,
              ),
            ),
            const SizedBox(height: 8),
            // Doctor attribution row
            Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  decoration: const BoxDecoration(shape: BoxShape.circle),
                  child: ClipOval(
                    child: offer.doctorAvatar.isNotEmpty
                        ? Image.asset(
                            offer.doctorAvatar,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(Icons.person, size: 16),
                          )
                        : const Icon(Icons.person, size: 16, color: Color(0xFF28006D)),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    offer.doctorAttribution,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w400,
                      fontSize: 12,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            // Financial Bento Box
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Column(
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        offer.discountBadge,
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                          color: isAccepted ? const Color(0xFF00696B) : const Color(0xFF00696B),
                        ),
                      ),
                      Text(
                        '\$${offer.originalAmount.toStringAsFixed(2)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w400,
                          fontSize: 12,
                          color: const Color(0xFF7A7583),
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    crossAxisAlignment: CrossAxisAlignment.baseline,
                    textBaseline: TextBaseline.alphabetic,
                    children: [
                      Text(
                        isAccepted
                            ? 'Paid Full Settlement'
                            : (offer.monthlyInstallment != null ? 'Flexible Monthly' : 'Final Patient Responsibility'),
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                          color: const Color(0xFF494552),
                        ),
                      ),
                      Text(
                        offer.monthlyInstallment ?? '\$${offer.amount.toStringAsFixed(2)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 24,
                          color: isAccepted ? const Color(0xFF00696B) : const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            // Validity row
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(Icons.event_outlined, size: 14, color: Color(0xFF5D2700)),
                    const SizedBox(width: 4),
                    Text(
                      isAccepted
                          ? 'Activated & Scheduled'
                          : (isDeclined ? 'Declined on Sep 04' : 'Valid until ${offer.validUntil}'),
                      style: GoogleFonts.plusJakartaSans(
                        fontWeight: FontWeight.w500,
                        fontSize: 12,
                        color: isAccepted
                            ? const Color(0xFF00696B)
                            : (isDeclined ? const Color(0xFFBA1A1A) : const Color(0xFF5D2700)),
                      ),
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                  decoration: BoxDecoration(
                    color: isAccepted
                        ? const Color(0xFFE5EEFF)
                        : (isDeclined ? const Color(0xFFEFF4FF) : const Color(0xFFFFDBC9).withOpacity(0.7)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    isAccepted ? 'Accepted Oct 18' : (isDeclined ? 'Archived' : '12 days left'),
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 11,
                      color: isAccepted
                          ? const Color(0xFF00696B)
                          : (isDeclined ? const Color(0xFF7A7583) : const Color(0xFF71360D)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            // CTA Button
            _buildCTAButton(context, offer),
          ],
        ),
      ),
    );
  }

  Widget _buildStatusPill(String status) {
    if (status == 'Accepted') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFF00696B),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.check, size: 12, color: Colors.white),
            const SizedBox(width: 4),
            Text(
              'ACCEPTED',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 11,
                color: Colors.white,
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      );
    } else if (status == 'Declined') {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFE5EEFF),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Text(
          'DECLINED',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            fontSize: 11,
            color: const Color(0xFF7A7583),
            letterSpacing: 0.5,
          ),
        ),
      );
    } else {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(
          color: const Color(0xFFFFDBC9),
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 6,
              height: 6,
              decoration: const BoxDecoration(
                color: Color(0xFFDD8D5D),
                shape: BoxShape.circle,
              ),
            ),
            const SizedBox(width: 4),
            Text(
              'PENDING',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                fontSize: 11,
                color: const Color(0xFF71360D),
                letterSpacing: 0.5,
              ),
            ),
          ],
        ),
      );
    }
  }

  Widget _buildCTAButton(BuildContext context, TreatmentOfferItem offer) {
    if (offer.status == 'Accepted') {
      return SizedBox(
        width: double.infinity,
        height: 44,
        child: OutlinedButton(
          onPressed: () {
            Navigator.pushNamed(context, AppRoutes.offerAcceptedConfirmation);
          },
          style: OutlinedButton.styleFrom(
            backgroundColor: const Color(0xFFE5EEFF),
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              const Icon(Icons.receipt_long_outlined, size: 16, color: Color(0xFF28006D)),
              const SizedBox(width: 8),
              Text(
                'View Receipt',
                style: GoogleFonts.plusJakartaSans(
                  fontWeight: FontWeight.w700,
                  fontSize: 14,
                  color: const Color(0xFF28006D),
                ),
              ),
            ],
          ),
        ),
      );
    } else if (offer.status == 'Declined') {
      return SizedBox(
        width: double.infinity,
        height: 44,
        child: OutlinedButton(
          onPressed: () {
            Navigator.pushNamed(context, AppRoutes.offerRejectedConfirmation);
          },
          style: OutlinedButton.styleFrom(
            backgroundColor: const Color(0xFFEFF4FF),
            side: BorderSide.none,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          ),
          child: Text(
            'Request New Quote',
            style: GoogleFonts.plusJakartaSans(
              fontWeight: FontWeight.w700,
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
        ),
      );
    } else {
      // Pending — always navigate to OfferDetailsPage, never FinancingOptionDetailsPage
      return SizedBox(
        width: double.infinity,
        height: 44,
        child: ElevatedButton(
          onPressed: () {
            Navigator.pushNamed(
              context,
              AppRoutes.treatmentOfferDetails,
              arguments: {'offerId': offer.id, 'offer': offer},
            );
          },
          style: ElevatedButton.styleFrom(
            padding: EdgeInsets.zero,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
          ),
          child: Ink(
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Container(
              alignment: Alignment.center,
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Review Offer',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 14,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.arrow_forward, size: 16, color: Colors.white),
                ],
              ),
            ),
          ),
        ),
      );
    }
  }
}

