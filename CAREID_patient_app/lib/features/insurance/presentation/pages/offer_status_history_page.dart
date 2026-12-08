import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/financing_api_service.dart';
import '../../data/mock_insurance_repository.dart';
import '../../data/treatment_offer_api_service.dart';
import '../../domain/models/insurance_models.dart';
import '../widgets/insurance_assets.dart';

/// Screen 77: Care ID - Offer Status & History (`20:27768`)
class OfferStatusHistoryPage extends StatefulWidget {
  final List<PatientTreatmentOffer>? initialOffersForTesting;
  final List<FinancingAgreementSnapshot>? initialAgreementsForTesting;

  const OfferStatusHistoryPage({
    super.key,
    this.initialOffersForTesting,
    this.initialAgreementsForTesting,
  });

  @override
  State<OfferStatusHistoryPage> createState() => _OfferStatusHistoryPageState();
}

class _OfferStatusHistoryPageState extends State<OfferStatusHistoryPage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'All Statuses';
  String _searchQuery = '';
  bool _isDemoMode = false;
  bool _isLoadingAgreements = true;
  String? _agreementsError;
  List<FinancingAgreementSnapshot> _agreements = [];
  bool _isLoadingOffers = true;
  String? _offersError;
  List<PatientTreatmentOffer> _liveOffers = [];
  Map<String, FinancingApplicationItem> _financingByOfferId = {};
  String? _downloadingAgreementId;

  bool get _useMockMode =>
      widget.initialOffersForTesting == null &&
      widget.initialAgreementsForTesting == null &&
      (MockInsuranceRepository.instance.isTestMode ||
          DemoPatientProfileStore.instance.isTestMode);

  @override
  void initState() {
    super.initState();
    if (widget.initialAgreementsForTesting != null) {
      _agreements = List<FinancingAgreementSnapshot>.from(
        widget.initialAgreementsForTesting!,
      );
      _isLoadingAgreements = false;
    } else {
      _loadAgreements();
    }
    if (widget.initialOffersForTesting != null) {
      _liveOffers = List<PatientTreatmentOffer>.from(
        widget.initialOffersForTesting!,
      );
      _isLoadingOffers = false;
    } else {
      _loadLiveOffers();
    }
  }

  Future<void> _loadLiveOffers() async {
    if (_useMockMode) {
      setState(() => _isLoadingOffers = false);
      return;
    }
    setState(() {
      _isLoadingOffers = true;
      _offersError = null;
    });
    try {
      final list = await TreatmentOfferApiService.instance.getOffers();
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
        _liveOffers = list;
        _financingByOfferId = financingMap;
        _isLoadingOffers = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _offersError = e.toString().replaceFirst('Exception: ', '');
        _isLoadingOffers = false;
      });
    }
  }

  Future<void> _loadAgreements() async {
    if (MockInsuranceRepository.instance.isTestMode) {
      setState(() => _isLoadingAgreements = false);
      return;
    }
    setState(() {
      _isLoadingAgreements = true;
      _agreementsError = null;
    });
    try {
      final list = await FinancingApiService.instance.getAgreements();
      if (!mounted) return;
      setState(() {
        _agreements = list;
        _isLoadingAgreements = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _agreementsError = e.toString().replaceFirst('Exception: ', '');
        _isLoadingAgreements = false;
      });
    }
  }

  Future<void> _downloadAgreementPdf(FinancingAgreementSnapshot agr) async {
    setState(() => _downloadingAgreementId = agr.id);
    try {
      final file = await FinancingApiService.instance.downloadConfirmationPdf(
        agreementId: agr.id,
        confirmationReference: agr.confirmationReference,
      );
      if (!mounted) return;
      setState(() => _downloadingAgreementId = null);
      await FinancingApiService.instance.openPdf(file);
    } catch (e) {
      if (!mounted) return;
      setState(() => _downloadingAgreementId = null);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFB91C1C),
        ),
      );
    }
  }

  void _showAgreementDetails(FinancingAgreementSnapshot agr) {
    final cur = agr.currency;
    String fmt(double v) => '$cur ${v.toStringAsFixed(2)}';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (_) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Financing Confirmation Snapshot',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 17,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF28006D),
                ),
              ),
              const SizedBox(height: 12),
              _detailLine('Confirmation Ref', agr.confirmationReference),
              _detailLine('Status', agr.status),
              _detailLine('Procedure', '${agr.procedureName} (${agr.procedureCode})'),
              _detailLine('Facility', agr.facilityName),
              _detailLine('Package', '${agr.financingProvider} • ${agr.packageName}'),
              _detailLine('Standard Charge', fmt(agr.standardCharge)),
              _detailLine('Facility Charge', fmt(agr.facilityAdjustedCharge)),
              _detailLine('Discount', '-${fmt(agr.offerDiscountAmount)}'),
              _detailLine('Discounted Cost', fmt(agr.discountedTreatmentCost)),
              _detailLine('APR / Tenure', '${agr.apr.toStringAsFixed(2)}% • ${agr.tenureMonths} mo'),
              _detailLine('Down Payment', fmt(agr.downPaymentAmount)),
              _detailLine('Processing Fee', fmt(agr.processingFee)),
              _detailLine('Est. Monthly EMI', fmt(agr.estimatedMonthlyInstallment)),
              _detailLine('Total Interest', fmt(agr.totalFinancingInterest)),
              _detailLine('Total Patient Payable', fmt(agr.totalPatientPayable)),
              const SizedBox(height: 14),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton.icon(
                  onPressed: () {
                    Navigator.pop(context);
                    _downloadAgreementPdf(agr);
                  },
                  icon: const Icon(Icons.picture_as_pdf_rounded),
                  label: const Text('Download Confirmation Pass'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _detailLine(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Expanded(
            child: Text(k,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 12, color: const Color(0xFF494552))),
          ),
          Expanded(
            child: Text(v,
                textAlign: TextAlign.right,
                style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30))),
          ),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final allOffers = MockInsuranceRepository.instance.historicalOffers;

    final filteredOffers = allOffers.where((offer) {
      // Filter chip matching
      if (_selectedFilter != 'All Statuses') {
        if (_selectedFilter.toLowerCase() == 'completed') {
          if (offer.status.toLowerCase() != 'completed') return false;
        } else if (offer.status.toLowerCase() != _selectedFilter.toLowerCase()) {
          return false;
        }
      }

      // Search query matching
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchTitle = offer.title.toLowerCase().contains(query);
        final matchClinic = offer.clinic.toLowerCase().contains(query);
        final matchRef = offer.referenceCode.toLowerCase().contains(query);
        if (!matchTitle && !matchClinic && !matchRef) {
          return false;
        }
      }

      return true;
    }).toList();

    final filteredLiveOffers = _liveOffers.where((offer) {
      if (_selectedFilter != 'All Statuses') {
        final f = _selectedFilter.toLowerCase();
        if (f == 'accepted' && !offer.isAccepted) return false;
        if (f == 'declined' && !offer.isDeclined) return false;
        if (f == 'expired' && !offer.isExpired) return false;
        if (f == 'completed' && !offer.isAccepted) return false;
      }
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        final matchProc = offer.procedureName.toLowerCase().contains(query) ||
            offer.procedureCode.toLowerCase().contains(query);
        final matchFac = offer.facilityName.toLowerCase().contains(query);
        final matchDoc = offer.doctorName.toLowerCase().contains(query);
        final matchRef = offer.offerNumber.toLowerCase().contains(query);
        if (!matchProc && !matchFac && !matchDoc && !matchRef) {
          return false;
        }
      }
      return true;
    }).toList();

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
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildTopActionRow(context),
                    const SizedBox(height: 16),
                    _buildSearchBar(),
                    const SizedBox(height: 16),
                    _useMockMode
                        ? _buildSummaryStatsRow(allOffers)
                        : _buildLiveSummaryStatsRow(_liveOffers),
                    const SizedBox(height: 16),
                    _buildFilterChipsRow(),
                    const SizedBox(height: 16),
                    _buildAcceptedAgreementsSection(),
                    const SizedBox(height: 16),
                    _useMockMode
                        ? _buildOffersList(filteredOffers)
                        : _buildLiveOffersSection(filteredLiveOffers),
                    const SizedBox(height: 16),
                    _buildSecurityNotice(),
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
      padding: const EdgeInsets.symmetric(horizontal: 24),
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
                      Navigator.of(context).pushReplacementNamed(AppRoutes.insuranceFinancingHub);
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
                    'Offer History',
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
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        padding: const EdgeInsets.all(2),
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          border: Border.all(color: const Color(0xFF3F1D8B), width: 2),
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            InsuranceAssets.avatarUserHub,
                            fit: BoxFit.cover,
                            errorBuilder: (_, __, ___) => const Icon(
                              Icons.person,
                              color: Color(0xFF28006D),
                              size: 24,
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

  Widget _buildTopActionRow(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Offer History',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  letterSpacing: -0.6,
                  color: const Color(0xFF28006D),
                ),
              ),
              Text(
                'Care ID Estimates &\nPlans',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  height: 1.25,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),

        // Quick Demo Interactive Toggle
        GestureDetector(
          onTap: () {
            setState(() {
              _isDemoMode = !_isDemoMode;
            });
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text(
                  _isDemoMode
                      ? 'Demo mode enabled: showing all audit records'
                      : 'Demo mode disabled: standard timeline view',
                  style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                backgroundColor: const Color(0xFF006E70),
                duration: const Duration(seconds: 1),
                behavior: SnackBarBehavior.floating,
              ),
            );
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
            decoration: BoxDecoration(
              color: _isDemoMode ? const Color(0xFF28006D) : const Color(0xFF56F5F8),
              borderRadius: BorderRadius.circular(9999),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 1,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.tune_rounded,
                  size: 16,
                  color: _isDemoMode ? Colors.white : const Color(0xFF006E70),
                ),
                const SizedBox(width: 6),
                Text(
                  'Demo\nToggle',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    height: 1.15,
                    color: _isDemoMode ? Colors.white : const Color(0xFF006E70),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildSearchBar() {
    return Container(
      height: 46,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withOpacity(0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) {
          setState(() {
            _searchQuery = val.trim();
          });
        },
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.w500,
          color: const Color(0xFF0B1C30),
        ),
        decoration: InputDecoration(
          hintText: 'Search treatment, clinic, or reference...',
          hintStyle: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF7A7583),
          ),
          prefixIcon: const Icon(
            Icons.search,
            size: 20,
            color: Color(0xFF7A7583),
          ),
          suffixIcon: _searchQuery.isNotEmpty
              ? IconButton(
                  icon: const Icon(Icons.close, size: 18, color: Color(0xFF7A7583)),
                  onPressed: () {
                    _searchController.clear();
                    setState(() {
                      _searchQuery = '';
                    });
                  },
                )
              : null,
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        ),
      ),
    );
  }

  Widget _buildLiveSummaryStatsRow(List<PatientTreatmentOffer> allOffers) {
    final total = allOffers.length;
    final accepted = allOffers.where((o) => o.isAccepted).length;
    final declined = allOffers.where((o) => o.isDeclined).length;
    final expired = allOffers.where((o) => o.isExpired).length;

    return Row(
      children: [
        _buildStatCard(
          title: 'Total',
          count: total.toString(),
          color: const Color(0xFF28006D),
          onTap: () {
            setState(() {
              _selectedFilter = 'All Statuses';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Accepted',
          count: accepted.toString(),
          color: const Color(0xFF00696B),
          onTap: () {
            setState(() {
              _selectedFilter = 'Accepted';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Declined',
          count: declined.toString(),
          color: const Color(0xFF7A7583),
          onTap: () {
            setState(() {
              _selectedFilter = 'Declined';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Expired',
          count: expired.toString(),
          color: const Color(0xFFBA1A1A),
          onTap: () {
            setState(() {
              _selectedFilter = 'Expired';
            });
          },
        ),
      ],
    );
  }

  Widget _buildSummaryStatsRow(List<HistoricalOfferItem> allOffers) {
    final total = allOffers.length;
    final accepted = allOffers.where((o) => o.status.toLowerCase() == 'accepted').length;
    final declined = allOffers.where((o) => o.status.toLowerCase() == 'declined').length;
    final expired = allOffers.where((o) => o.status.toLowerCase() == 'expired').length;

    return Row(
      children: [
        _buildStatCard(
          title: 'Total',
          count: total.toString(),
          color: const Color(0xFF28006D),
          onTap: () {
            setState(() {
              _selectedFilter = 'All Statuses';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Accepted',
          count: accepted.toString(),
          color: const Color(0xFF00696B),
          onTap: () {
            setState(() {
              _selectedFilter = 'Accepted';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Declined',
          count: declined.toString(),
          color: const Color(0xFF7A7583),
          onTap: () {
            setState(() {
              _selectedFilter = 'Declined';
            });
          },
        ),
        const SizedBox(width: 8),
        _buildStatCard(
          title: 'Expired',
          count: expired.toString(),
          color: const Color(0xFFBA1A1A),
          onTap: () {
            setState(() {
              _selectedFilter = 'Expired';
            });
          },
        ),
      ],
    );
  }

  Widget _buildStatCard({
    required String title,
    required String count,
    required Color color,
    required VoidCallback onTap,
  }) {
    final isCurrent = (_selectedFilter == title) ||
        (title == 'Total' && _selectedFilter == 'All Statuses');

    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        behavior: HitTestBehavior.opaque,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 6),
          decoration: BoxDecoration(
            color: const Color(0xFFE5EEFF),
            borderRadius: BorderRadius.circular(12),
            border: isCurrent
                ? Border.all(color: const Color(0xFF28006D), width: 1.5)
                : null,
            boxShadow: [
              BoxShadow(
                color: Colors.black.withOpacity(0.05),
                blurRadius: 1,
                offset: const Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            children: [
              Text(
                count,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 24,
                  fontWeight: FontWeight.w600,
                  color: color,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFilterChipsRow() {
    final chips = ['All Statuses', 'Accepted', 'Declined', 'Completed', 'Expired'];

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: chips.map((chip) {
          final isSelected = _selectedFilter.toLowerCase() == chip.toLowerCase();
          return Padding(
            padding: const EdgeInsets.only(right: 8.0),
            child: GestureDetector(
              onTap: () {
                setState(() {
                  _selectedFilter = chip;
                });
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF28006D) : Colors.white,
                  borderRadius: BorderRadius.circular(9999),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withOpacity(0.05),
                      blurRadius: 1,
                      offset: const Offset(0, 1),
                    ),
                  ],
                ),
                child: Text(
                  chip,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF494552),
                  ),
                ),
              ),
            ),
          );
        }).toList(),
      ),
    );
  }

  Widget _buildAcceptedAgreementsSection() {
    if (_isLoadingAgreements) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_agreementsError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _agreementsError!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
            TextButton(
              onPressed: _loadAgreements,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final query = _searchQuery.trim().toLowerCase();
    final filtered = _agreements.where((a) {
      if (_selectedFilter != 'All Statuses') {
        final f = _selectedFilter.toLowerCase();
        if (f == 'accepted' && !a.status.toUpperCase().contains('ACCEPTED')) {
          return false;
        }
        if (f != 'accepted' && a.status.toLowerCase() != f) {
          return false;
        }
      }
      if (query.isNotEmpty) {
        return a.confirmationReference.toLowerCase().contains(query) ||
            a.procedureName.toLowerCase().contains(query) ||
            a.facilityName.toLowerCase().contains(query) ||
            a.packageName.toLowerCase().contains(query);
      }
      return true;
    }).toList();

    if (filtered.isEmpty) {
      return const SizedBox.shrink();
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Accepted Treatment Financing (${filtered.length})',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF28006D),
          ),
        ),
        const SizedBox(height: 10),
        ...filtered.map((agr) {
          final isDownloading = _downloadingAgreementId == agr.id;
          final dateText = agr.acceptedAt.length >= 10
              ? agr.acceptedAt.substring(0, 10)
              : agr.acceptedAt;
          return Container(
            width: double.infinity,
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 8, vertical: 3),
                      decoration: BoxDecoration(
                        color: const Color(0xFFDCE9FF),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Text(
                        agr.confirmationReference,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ),
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: const Color(0xFF00696B).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          agr.status,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF00696B),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  '${agr.procedureName} (${agr.procedureCode})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  '${agr.facilityName} • ${agr.financingProvider} (${agr.packageName})',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: const Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Text(
                        'Accepted: $dateText',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11.5,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${agr.currency} ${agr.totalPatientPayable.toStringAsFixed(2)}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => _showAgreementDetails(agr),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF28006D),
                          side: const BorderSide(color: Color(0xFF28006D)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                        child: const Text('View Details'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ElevatedButton.icon(
                        onPressed: isDownloading
                            ? null
                            : () => _downloadAgreementPdf(agr),
                        icon: isDownloading
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(
                                    strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.picture_as_pdf_rounded,
                                size: 16),
                        label: Text(
                          isDownloading ? 'PDF...' : 'Download Pass',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF28006D),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(10),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        }),
      ],
    );
  }

  Widget _buildLiveOffersSection(List<PatientTreatmentOffer> offers) {
    if (_isLoadingOffers) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 20),
        child: Center(child: CircularProgressIndicator(color: Color(0xFF28006D))),
      );
    }

    if (_offersError != null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _offersError!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
            TextButton(
              onPressed: _loadLiveOffers,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Doctor-Issued Treatment Offers (${offers.length})',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: const Color(0xFF28006D),
          ),
        ),
        const SizedBox(height: 10),
        if (offers.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE5EEFF)),
            ),
            child: Column(
              children: [
                const Icon(
                  Icons.inventory_2_outlined,
                  size: 38,
                  color: Color(0xFF7A7583),
                ),
                const SizedBox(height: 10),
                Text(
                  'No Treatment Offers Found',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Doctor-issued treatment offers matching your filters will appear here.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          )
        else
          ...offers.map(
            (offer) => Padding(
              padding: const EdgeInsets.only(bottom: 12.0),
              child: _buildLiveOfferHistoryCard(offer),
            ),
          ),
      ],
    );
  }

  Widget _buildOfferFinancingBadge(FinancingApplicationItem? app) {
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
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        'Financing: $label',
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: fg,
        ),
      ),
    );
  }

  Widget _buildLiveOfferHistoryCard(PatientTreatmentOffer offer) {
    final isAccepted = offer.isAccepted;
    final isDeclined = offer.isDeclined;
    final isExpired = offer.isExpired;
    final cur = offer.currency;

    final Color badgeBg = isAccepted
        ? const Color(0xFF00696B).withValues(alpha: 0.12)
        : (isDeclined || isExpired
            ? const Color(0xFFFFDAD6)
            : const Color(0xFFFFDBC9));
    final Color badgeFg = isAccepted
        ? const Color(0xFF00696B)
        : (isDeclined || isExpired
            ? const Color(0xFF93000A)
            : const Color(0xFF71360D));

    return GestureDetector(
      onTap: () async {
        await Navigator.of(context).pushNamed(
          AppRoutes.treatmentOfferDetails,
          arguments: {'offerId': offer.id, 'offer': offer},
        );
        if (mounted) _loadLiveOffers();
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCE9FF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    offer.offerNumber,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
                Flexible(
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      offer.status,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: badgeFg,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (isAccepted && offer.financingEligible) ...[
              _buildOfferFinancingBadge(_financingByOfferId[offer.id]),
              const SizedBox(height: 8),
            ],
            Text(
              offer.procedureCode.isNotEmpty
                  ? '${offer.procedureName} (${offer.procedureCode})'
                  : offer.procedureName,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              '${offer.facilityName} • ${offer.doctorName}',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'Valid until: ${offer.formattedValidUntil}',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '$cur ${offer.netPayable.toStringAsFixed(2)}',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOffersList(List<HistoricalOfferItem> offers) {
    if (offers.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE5EEFF)),
        ),
        child: Column(
          children: [
            const Icon(Icons.inventory_2_outlined, size: 40, color: Color(0xFF7A7583)),
            const SizedBox(height: 12),
            Text(
              'No Offer History Found',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'No offers matched your filter criteria or search query.',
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

    return Column(
      children: offers.map((offer) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 12.0),
          child: _buildHistoricalOfferCard(offer),
        );
      }).toList(),
    );
  }

  Widget _buildHistoricalOfferCard(HistoricalOfferItem offer) {
    final isExpired = offer.status.toLowerCase() == 'expired';

    IconData getCategoryIcon(String cat) {
      switch (cat.toLowerCase()) {
        case 'vision':
          return Icons.remove_red_eye_outlined;
        case 'therapy':
          return Icons.accessibility_new_rounded;
        case 'dental':
        default:
          return Icons.medical_services_outlined;
      }
    }

    return GestureDetector(
      onTap: () {
        Navigator.of(context).pushNamed(AppRoutes.treatmentOfferDetails);
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: isExpired ? Colors.white.withOpacity(0.92) : Colors.white,
          borderRadius: BorderRadius.circular(16),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withOpacity(0.05),
              blurRadius: 2,
              offset: const Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Header Row: Icon + Title/Clinic + Optional Expired pill
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5EEFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Center(
                    child: Icon(
                      getCategoryIcon(offer.category),
                      color: const Color(0xFF28006D),
                      size: 22,
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        offer.clinic,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
                if (isExpired)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: const Color(0xFFDCE9FF),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.schedule, size: 12, color: Color(0xFF7A7583)),
                        const SizedBox(width: 4),
                        Text(
                          'Expired',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF7A7583),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),

            const SizedBox(height: 14),

            // Middle Box (Amount / Benefit / Status / Discount)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  // Left: Amount Label + Value
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        offer.amountLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF494552),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '\$${offer.amount.toStringAsFixed(2)}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: isExpired
                              ? const Color(0xFF7A7583)
                              : (offer.status.toLowerCase() == 'declined'
                                  ? const Color(0xFF0B1C30)
                                  : const Color(0xFF28006D)),
                          decoration: isExpired ? TextDecoration.lineThrough : null,
                        ),
                      ),
                    ],
                  ),

                  // Right: Dynamic detail or status pill
                  if (offer.savedAmount != null)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Insurance Benefit',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF00696B),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Saved \$${offer.savedAmount!.toStringAsFixed(2)}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF00696B),
                          ),
                        ),
                      ],
                    )
                  else if (offer.badgeText == 'Cash Discount')
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF56F5F8).withOpacity(0.4),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Cash Discount',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF006E70),
                        ),
                      ),
                    )
                  else if (offer.badgeText != null)
                    Text(
                      offer.badgeText!,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF7A7583),
                      ),
                    ),
                ],
              ),
            ),

            const SizedBox(height: 12),

            // Footer Row: Date + Reference Code
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.calendar_today_outlined,
                      size: 14,
                      color: Color(0xFF494552),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      offer.date,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
                Text(
                  offer.referenceCode.startsWith('Ref:')
                      ? offer.referenceCode
                      : 'Ref: ${offer.referenceCode}',
                  style: GoogleFonts.robotoMono(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF7A7583),
                    letterSpacing: 0.3,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSecurityNotice() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: Colors.white,
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.05),
                  blurRadius: 1,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: const Center(
              child: Icon(
                Icons.security_rounded,
                size: 16,
                color: Color(0xFF00696B),
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Secure Healthcare ID Guarantee',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'All past financial estimates comply with patient billing transparency standards.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    height: 1.35,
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
}

