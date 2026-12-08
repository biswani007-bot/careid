import 'package:flutter/material.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';

class DoctorOfferStatusHistoryScreen extends StatefulWidget {
  final String? offerId;
  final TreatmentOfferModel? initialOffer;

  const DoctorOfferStatusHistoryScreen({
    super.key,
    this.offerId,
    this.initialOffer,
  });

  @override
  State<DoctorOfferStatusHistoryScreen> createState() =>
      _DoctorOfferStatusHistoryScreenState();
}

class _DoctorOfferStatusHistoryScreenState
    extends State<DoctorOfferStatusHistoryScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  TreatmentOfferModel? _offer;
  ClinicalHandoffModel? _handoff;
  OfferClearanceModel? _clearance;
  List<OfferAppointmentItem> _appointments = [];

  bool _isLoading = true;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadAll();
    }
  }

  String? _resolveOfferId() {
    if (widget.offerId != null && widget.offerId!.isNotEmpty) {
      return widget.offerId;
    }
    if (widget.initialOffer != null) return widget.initialOffer!.id;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.isNotEmpty) return args;
    if (args is TreatmentOfferModel) return args.id;
    if (args is Map) {
      if (args['offerId'] != null) return args['offerId'].toString();
      if (args['offer'] is TreatmentOfferModel) {
        return (args['offer'] as TreatmentOfferModel).id;
      }
    }
    return null;
  }

  Future<void> _loadAll() async {
    final id = _resolveOfferId();
    if (id == null || id.isEmpty) {
      setState(() {
        _isLoading = false;
        _error = 'Treatment offer ID is missing.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      final offer = await _service.getOfferById(id);
      ClinicalHandoffModel? handoff;
      OfferClearanceModel? clearance;
      List<OfferAppointmentItem> appointments = [];

      try {
        handoff = await _service.getClinicalHandoff(id);
      } catch (_) {}
      try {
        clearance = await _service.getOfferClearance(id);
      } catch (_) {}
      try {
        appointments = await _service.getOfferAppointments(id);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _offer = offer;
        _handoff = handoff;
        _clearance = clearance;
        _appointments = appointments;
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

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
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
        title: Text(
          'Treatment Status & History',
          style: AppTypography.cardTitle.copyWith(fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryPurple),
            onPressed: _loadAll,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to Load Status',
                  message: _error!,
                  buttonText: 'Retry',
                  onButtonPressed: _loadAll,
                  isError: true,
                )
              : offer == null
                  ? const EmptyStateView(
                      icon: Icons.history_rounded,
                      title: 'Offer Not Found',
                      message: 'No treatment offer details available.',
                    )
                  : RefreshIndicator(
                      onRefresh: _loadAll,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                        children: [
                          _buildStageSummaryCard(offer),
                          const SizedBox(height: 16),
                          _buildAppointmentsCard(),
                          const SizedBox(height: 16),
                          _buildTimelineCard(offer),
                        ],
                      ),
                    ),
    );
  }

  Widget _buildStageSummaryCard(TreatmentOfferModel offer) {
    final handoffDone = _handoff?.handoffRecorded == true;
    final clearanceStatus = _clearance?.effectiveOverallStatus ?? 'PENDING';
    final hasAppt = _appointments.any((a) =>
        a.status.toUpperCase() != 'CANCELLED' &&
        a.status.toUpperCase() != 'NO_SHOW');

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  offer.displayProcedureName,
                  style: AppTypography.cardTitle,
                ),
              ),
              StatusBadge(
                label: offer.status.replaceAll('_', ' '),
                severity: offer.isAccepted
                    ? BadgeSeverity.success
                    : (offer.isDeclined || offer.isCancelled || offer.isExpired
                        ? BadgeSeverity.critical
                        : BadgeSeverity.info),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              StatusBadge(
                label: handoffDone ? 'Handoff: Recorded' : 'Handoff: Pending',
                severity:
                    handoffDone ? BadgeSeverity.success : BadgeSeverity.warning,
              ),
              StatusBadge(
                label: 'Clearance: $clearanceStatus',
                severity: clearanceStatus == 'CLEARED'
                    ? BadgeSeverity.success
                    : (clearanceStatus == 'REJECTED'
                        ? BadgeSeverity.critical
                        : BadgeSeverity.warning),
              ),
              StatusBadge(
                label: hasAppt ? 'Procedure: Scheduled' : 'Procedure: Unscheduled',
                severity:
                    hasAppt ? BadgeSeverity.success : BadgeSeverity.neutral,
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildAppointmentsCard() {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Linked Procedure Appointments', style: AppTypography.cardTitle),
          const SizedBox(height: 10),
          if (_appointments.isEmpty)
            Text(
              'No procedure appointments booked yet.',
              style: AppTypography.bodyMedium,
            )
          else
            ..._appointments.map(
              (a) => Padding(
                padding: const EdgeInsets.only(bottom: 10),
                child: Row(
                  children: [
                    const Icon(
                      Icons.event_available_rounded,
                      color: AppColors.primaryPurple,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${a.appointmentDate} at ${a.startTime}',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Text(
                            '${a.durationMinutes} min${a.facilityName != null ? ' • ${a.facilityName}' : ''}',
                            style: AppTypography.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    StatusBadge(
                      label: a.status,
                      severity: a.status.toUpperCase() == 'CANCELLED'
                          ? BadgeSeverity.critical
                          : BadgeSeverity.success,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildTimelineCard(TreatmentOfferModel offer) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Lifecycle Timeline', style: AppTypography.cardTitle),
          const SizedBox(height: 12),
          if (offer.history.isEmpty)
            Text('No lifecycle events recorded yet.',
                style: AppTypography.bodyMedium)
          else
            ...offer.history.map(
              (h) => Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      margin: const EdgeInsets.only(top: 4),
                      width: 10,
                      height: 10,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryPurple,
                        shape: BoxShape.circle,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            '${h.action.replaceAll('_', ' ')} (${h.newStatus})',
                            style: AppTypography.bodyMedium.copyWith(
                              color: AppColors.textPrimary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (h.notes != null && h.notes!.isNotEmpty)
                            Text(h.notes!, style: AppTypography.bodySmall),
                          Text(
                            h.createdAt.length >= 16
                                ? '${h.createdAt.substring(0, 10)} ${h.createdAt.substring(11, 16)}'
                                : h.createdAt,
                            style: AppTypography.bodySmall,
                          ),
                        ],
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
}
