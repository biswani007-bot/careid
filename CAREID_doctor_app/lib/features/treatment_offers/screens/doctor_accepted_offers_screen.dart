import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';

class _AcceptedOfferProgress {
  final bool handoffRecorded;
  final String clearanceStatus;
  final bool appointmentScheduled;
  final int appointmentCount;

  const _AcceptedOfferProgress({
    this.handoffRecorded = false,
    this.clearanceStatus = 'PENDING',
    this.appointmentScheduled = false,
    this.appointmentCount = 0,
  });
}

class DoctorAcceptedOffersScreen extends StatefulWidget {
  const DoctorAcceptedOffersScreen({super.key});

  @override
  State<DoctorAcceptedOffersScreen> createState() =>
      _DoctorAcceptedOffersScreenState();
}

class _DoctorAcceptedOffersScreenState
    extends State<DoctorAcceptedOffersScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  List<TreatmentOfferModel> _offers = [];
  Map<String, _AcceptedOfferProgress> _progressMap = {};
  bool _isLoading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadAcceptedOffers();
  }

  Future<void> _loadAcceptedOffers() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _error = null;
      });
    }
    try {
      final ratified = await _service.getTreatmentOffers(
        status: 'RATIFIED_ACCEPTED',
        limit: 50,
      );
      final acceptedOnly = ratified.where((o) => o.isAccepted).toList();
      final Map<String, _AcceptedOfferProgress> progress = {};

      await Future.wait(acceptedOnly.map((offer) async {
        bool handoffDone = false;
        String clearanceStatus = 'PENDING';
        bool scheduled = false;
        int apptCount = 0;

        try {
          final h = await _service.getClinicalHandoff(offer.id);
          handoffDone = h.handoffRecorded;
        } catch (_) {}

        try {
          final c = await _service.getOfferClearance(offer.id);
          clearanceStatus = c.effectiveOverallStatus;
        } catch (_) {}

        try {
          final appts = await _service.getOfferAppointments(offer.id);
          final active = appts
              .where((a) =>
                  a.status.toUpperCase() != 'CANCELLED' &&
                  a.status.toUpperCase() != 'NO_SHOW')
              .toList();
          apptCount = active.length;
          scheduled = active.isNotEmpty;
        } catch (_) {}

        progress[offer.id] = _AcceptedOfferProgress(
          handoffRecorded: handoffDone,
          clearanceStatus: clearanceStatus,
          appointmentScheduled: scheduled,
          appointmentCount: apptCount,
        );
      }));

      if (!mounted) return;
      setState(() {
        _offers = acceptedOnly;
        _progressMap = progress;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _error = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _openOfferDetail(TreatmentOfferModel offer) async {
    await Navigator.pushNamed(
      context,
      AppRoutes.treatmentOfferDetail,
      arguments: {'offerId': offer.id, 'offer': offer},
    );
    if (mounted) _loadAcceptedOffers();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceWhite,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(
            Icons.arrow_back_ios_new_rounded,
            size: 18,
            color: AppColors.textPrimary,
          ),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Accepted Treatment Offers',
              style: AppTypography.cardTitle.copyWith(fontSize: 17),
            ),
            Text(
              'Post-acceptance care coordination queue',
              style: AppTypography.bodySmall,
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryPurple),
            onPressed: _loadAcceptedOffers,
          ),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _loadAcceptedOffers,
        child: _isLoading
            ? const Center(child: CircularProgressIndicator())
            : _error != null
                ? ListView(
                    children: [
                      EmptyStateView(
                        icon: Icons.error_outline_rounded,
                        title: 'Unable to Load Accepted Offers',
                        message: _error!,
                        buttonText: 'Retry',
                        onButtonPressed: _loadAcceptedOffers,
                        isError: true,
                      ),
                    ],
                  )
                : _offers.isEmpty
                    ? ListView(
                        children: [
                          EmptyStateView(
                            icon: Icons.verified_outlined,
                            title: 'No Accepted Offers Yet',
                            message:
                                'Once a patient ratifies and accepts a treatment offer, it will appear here for handoff, clearance, and procedure scheduling.',
                            buttonText: 'View All Offers',
                            onButtonPressed: () => Navigator.pushReplacementNamed(
                              context,
                              AppRoutes.treatmentOffers,
                            ),
                          ),
                        ],
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
                        itemCount: _offers.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) =>
                            _buildAcceptedOfferCard(_offers[index]),
                      ),
      ),
      bottomNavigationBar: const AppBottomNav(currentIndex: 0),
    );
  }

  Widget _buildAcceptedOfferCard(TreatmentOfferModel offer) {
    final progress =
        _progressMap[offer.id] ?? const _AcceptedOfferProgress();

    final clearanceSeverity = progress.clearanceStatus == 'CLEARED'
        ? BadgeSeverity.success
        : (progress.clearanceStatus == 'REJECTED'
            ? BadgeSeverity.critical
            : BadgeSeverity.warning);

    final clearanceLabel = progress.clearanceStatus == 'CLEARED'
        ? 'Clearance: Cleared'
        : (progress.clearanceStatus == 'REJECTED'
            ? 'Clearance: Rejected'
            : (progress.clearanceStatus == 'PARTIALLY_CLEARED'
                ? 'Clearance: Partial'
                : 'Clearance: Pending'));

    return AppCard(
      onTap: () => _openOfferDetail(offer),
      leftAccentColor: AppColors.successGreen,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                offer.offerNumber.isNotEmpty ? offer.offerNumber : offer.id,
                style: AppTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryPurple,
                ),
              ),
              const Spacer(),
              StatusBadge(
                label: offer.status.replaceAll('_', ' '),
                severity: BadgeSeverity.success,
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            offer.displayProcedureName,
            style: AppTypography.cardTitle,
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.person_outline_rounded,
                size: 15,
                color: AppColors.textSecondary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  offer.patientName?.isNotEmpty == true
                      ? offer.patientName!
                      : offer.patientProfileId,
                  style: AppTypography.bodyMedium,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Text(
                '${offer.currency} ${offer.netPayable.toStringAsFixed(2)}',
                style: AppTypography.cardTitle.copyWith(
                  color: AppColors.deepPurpleText,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              StatusBadge(
                label: progress.handoffRecorded
                    ? 'Handoff: Recorded'
                    : 'Handoff: Pending',
                severity: progress.handoffRecorded
                    ? BadgeSeverity.success
                    : BadgeSeverity.warning,
              ),
              StatusBadge(
                label: clearanceLabel,
                severity: clearanceSeverity,
              ),
              StatusBadge(
                label: progress.appointmentScheduled
                    ? 'Scheduled (${progress.appointmentCount})'
                    : 'Scheduled: Pending',
                severity: progress.appointmentScheduled
                    ? BadgeSeverity.success
                    : BadgeSeverity.info,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              TextButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.offerClinicalHandoff,
                  arguments: {'offerId': offer.id, 'offer': offer},
                ).then((_) {
                  if (mounted) _loadAcceptedOffers();
                }),
                icon: const Icon(Icons.assignment_turned_in_outlined, size: 16),
                label: const Text('Handoff'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.offerClearance,
                  arguments: {'offerId': offer.id, 'offer': offer},
                ).then((_) {
                  if (mounted) _loadAcceptedOffers();
                }),
                icon: const Icon(Icons.fact_check_outlined, size: 16),
                label: const Text('Clearance'),
              ),
              TextButton.icon(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.offerProcedureAvailability,
                  arguments: {'offerId': offer.id, 'offer': offer},
                ).then((_) {
                  if (mounted) _loadAcceptedOffers();
                }),
                icon: const Icon(Icons.calendar_month_outlined, size: 16),
                label: const Text('Schedule'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
