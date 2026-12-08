import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../data/models/clinical_models.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';

class DoctorTreatmentOffersScreen extends StatefulWidget {
  final dynamic patientArg;

  const DoctorTreatmentOffersScreen({super.key, this.patientArg});

  @override
  State<DoctorTreatmentOffersScreen> createState() =>
      _DoctorTreatmentOffersScreenState();
}

class _DoctorTreatmentOffersScreenState
    extends State<DoctorTreatmentOffersScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  static const List<String> _statusFilters = [
    'ALL',
    'DRAFT',
    'DISPATCHED',
    'PATIENT_REVIEWING',
    'RATIFIED_ACCEPTED',
    'DECLINED',
    'CANCELLED',
  ];

  String _selectedStatus = 'ALL';
  List<TreatmentOfferModel> _offers = [];
  bool _isLoading = true;
  String? _error;
  bool _initialized = false;
  Patient? _patientFilter;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _patientFilter = _resolvePatientArg();
      _loadOffers();
    }
  }

  Patient? _resolvePatientArg() {
    final raw = widget.patientArg ?? ModalRoute.of(context)?.settings.arguments;
    if (raw is Patient) return raw;
    if (raw is Map && raw['patient'] is Patient) {
      return raw['patient'] as Patient;
    }
    if (raw is Map && raw['patientId'] != null) {
      return Patient(
        id: raw['patientId'].toString(),
        name: raw['patientName']?.toString() ?? 'Patient',
        age: 0,
        gender: 'Unknown',
        bloodGroup: '',
        careId: '',
      );
    }
    return null;
  }

  Future<void> _loadOffers() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final list = await _service.getTreatmentOffers(
        status: _selectedStatus == 'ALL' ? null : _selectedStatus,
        patientId: _patientFilter?.resolvedBookingAccountId,
        limit: 50,
      );
      if (!mounted) return;
      setState(() {
        _offers = list;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _offers = [];
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openCreateOffer() async {
    await Navigator.pushNamed(
      context,
      AppRoutes.treatmentOfferCreate,
      arguments: _patientFilter,
    );
    if (mounted) _loadOffers();
  }

  Future<void> _openDetail(TreatmentOfferModel offer) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.treatmentOfferDetail,
      arguments: {'offerId': offer.id, 'offer': offer},
    );
    if (mounted) _loadOffers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceWhite,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 18, color: AppColors.textPrimary),
          onPressed: () {
            if (Navigator.canPop(context)) {
              Navigator.pop(context);
            } else {
              Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
            }
          },
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Treatment Offers',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (_patientFilter != null)
              Text(
                'Patient: ${_patientFilter!.name}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Cash Discount Requests',
            icon: const Icon(Icons.percent_rounded, color: AppColors.primaryPurple),
            onPressed: () => Navigator.pushNamed(
              context,
              AppRoutes.cashDiscountRequests,
            ),
          ),
          IconButton(
            tooltip: 'Accepted Queue',
            icon: const Icon(Icons.verified_outlined, color: AppColors.successGreen),
            onPressed: () => Navigator.pushNamed(
              context,
              AppRoutes.acceptedTreatmentOffers,
            ).then((_) {
              if (mounted) _loadOffers();
            }),
          ),
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryPurple),
            onPressed: _loadOffers,
          ),
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: TextButton.icon(
              onPressed: _openCreateOffer,
              icon: const Icon(Icons.add_rounded, size: 18),
              label: const Text('New'),
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                backgroundColor: AppColors.primaryPurple,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          _buildFilterBar(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _loadOffers,
              child: _isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : _error != null
                      ? _buildErrorState()
                      : _offers.isEmpty
                          ? _buildEmptyState()
                          : ListView.separated(
                              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
                              itemCount: _offers.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) =>
                                  _buildOfferCard(_offers[index]),
                            ),
            ),
          ),
        ],
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 0),
    );
  }

  Widget _buildFilterBar() {
    return Container(
      color: AppColors.surfaceWhite,
      padding: const EdgeInsets.symmetric(vertical: 10),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          children: _statusFilters.map((status) {
            final selected = _selectedStatus == status;
            final label = _formatStatusLabel(status);
            return Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(
                  label,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: selected ? Colors.white : AppColors.textSecondary,
                  ),
                ),
                selected: selected,
                selectedColor: AppColors.primaryPurple,
                backgroundColor: AppColors.surfacePillGray,
                onSelected: (_) {
                  if (_selectedStatus != status) {
                    setState(() => _selectedStatus = status);
                    _loadOffers();
                  }
                },
              ),
            );
          }).toList(),
        ),
      ),
    );
  }

  Widget _buildOfferCard(TreatmentOfferModel offer) {
    final statusColor = _statusColor(offer.status);
    final statusBg = _statusBgColor(offer.status);
    return InkWell(
      onTap: () => _openDetail(offer),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: AppColors.surfaceWhite,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.borderSubtle),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0A000000),
              blurRadius: 8,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  offer.offerNumber.isNotEmpty ? offer.offerNumber : 'Draft Offer',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: AppColors.primaryPurple,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusBg,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _formatStatusLabel(offer.status),
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              offer.displayProcedureName,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: AppColors.textPrimary,
              ),
            ),
            if (offer.displayProcedureCode.isNotEmpty) ...[
              const SizedBox(height: 2),
              Text(
                'CPT: ${offer.displayProcedureCode}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(Icons.person_outline_rounded,
                    size: 16, color: AppColors.textSecondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    offer.patientName?.isNotEmpty == true
                        ? offer.patientName!
                        : 'Patient ${offer.patientProfileId.substring(0, offer.patientProfileId.length.clamp(0, 8))}',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppColors.textPrimary,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Text(
                  '${offer.currency} ${offer.netPayable.toStringAsFixed(2)}',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: AppColors.deepPurpleText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Icon(
                  offer.financingEligible
                      ? Icons.credit_card_rounded
                      : Icons.payments_outlined,
                  size: 14,
                  color: AppColors.tealButton,
                ),
                const SizedBox(width: 4),
                Text(
                  offer.financingEligible
                      ? 'Financing (${offer.recommendedTenureMonths ?? 12} mo)'
                      : 'Full Payment',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    color: AppColors.tealButton,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                Text(
                  offer.patientRespondedAt != null
                      ? 'Accepted ${_shortDate(offer.patientRespondedAt!)}'
                      : 'Valid until ${_shortDate(offer.validUntil)}',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyState() {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 48),
        const Icon(Icons.medical_services_outlined,
            size: 56, color: AppColors.textMuted),
        const SizedBox(height: 16),
        const Text(
          'No treatment offers found',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 8),
        const Text(
          'Create a transparent, itemized treatment proposal for a patient to review and ratify.',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        ),
        const SizedBox(height: 24),
        Center(
          child: ElevatedButton.icon(
            onPressed: _openCreateOffer,
            icon: const Icon(Icons.add_rounded),
            label: const Text('Create Treatment Offer'),
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primaryPurple,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildErrorState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline_rounded,
                size: 48, color: AppColors.criticalRed),
            const SizedBox(height: 12),
            Text(
              _error ?? 'Unable to load treatment offers.',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),
            ElevatedButton(
              onPressed: _loadOffers,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primaryPurple,
                foregroundColor: Colors.white,
              ),
              child: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  String _formatStatusLabel(String status) {
    switch (status.toUpperCase()) {
      case 'ALL':
        return 'All';
      case 'DRAFT':
        return 'Draft';
      case 'DISPATCHED':
        return 'Dispatched';
      case 'PATIENT_REVIEWING':
        return 'Reviewing';
      case 'RATIFIED_ACCEPTED':
      case 'ACCEPTED':
        return 'Accepted';
      case 'DECLINED':
        return 'Declined';
      case 'CANCELLED':
        return 'Cancelled';
      case 'EXPIRED':
        return 'Expired';
      default:
        return status;
    }
  }

  Color _statusColor(String status) {
    switch (status.toUpperCase()) {
      case 'RATIFIED_ACCEPTED':
      case 'ACCEPTED':
        return AppColors.successGreen;
      case 'DISPATCHED':
      case 'PATIENT_REVIEWING':
        return AppColors.tealButton;
      case 'DECLINED':
      case 'CANCELLED':
      case 'EXPIRED':
        return AppColors.criticalRed;
      default:
        return AppColors.primaryPurple;
    }
  }

  Color _statusBgColor(String status) {
    switch (status.toUpperCase()) {
      case 'RATIFIED_ACCEPTED':
      case 'ACCEPTED':
        return AppColors.successBg;
      case 'DISPATCHED':
      case 'PATIENT_REVIEWING':
        return const Color(0xFFE0F7FA);
      case 'DECLINED':
      case 'CANCELLED':
      case 'EXPIRED':
        return AppColors.criticalBg;
      default:
        return AppColors.purpleSurface;
    }
  }

  String _shortDate(String iso) {
    if (iso.length >= 10) return iso.substring(0, 10);
    return iso;
  }
}
