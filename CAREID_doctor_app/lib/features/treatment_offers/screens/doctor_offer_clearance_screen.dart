import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_button.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/empty_state_view.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';

class DoctorOfferClearanceScreen extends StatefulWidget {
  final String? offerId;
  final TreatmentOfferModel? initialOffer;

  const DoctorOfferClearanceScreen({
    super.key,
    this.offerId,
    this.initialOffer,
  });

  @override
  State<DoctorOfferClearanceScreen> createState() =>
      _DoctorOfferClearanceScreenState();
}

class _DoctorOfferClearanceScreenState
    extends State<DoctorOfferClearanceScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  TreatmentOfferModel? _offer;
  OfferClearanceModel? _clearance;
  bool _isLoading = true;
  bool _isUpdating = false;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadData();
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

  TreatmentOfferModel? _resolveInitialOffer() {
    if (widget.initialOffer != null) return widget.initialOffer;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is TreatmentOfferModel) return args;
    if (args is Map && args['offer'] is TreatmentOfferModel) {
      return args['offer'] as TreatmentOfferModel;
    }
    return null;
  }

  Future<void> _loadData() async {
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
      final offer = _resolveInitialOffer() ?? await _service.getOfferById(id);
      final clearance = await _service.getOfferClearance(id);
      if (!mounted) return;
      setState(() {
        _offer = offer;
        _clearance = clearance;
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

  Future<void> _submitDecision(
    ClearanceRequirementItem item,
    String targetStatus,
  ) async {
    final offer = _offer;
    if (offer == null || !offer.isAcceptedAndValid || _isUpdating) return;

    final remarksController = TextEditingController(text: item.notes ?? '');
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          targetStatus == 'CLEARED'
              ? 'Clear Requirement'
              : 'Reject Requirement',
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${item.name} (${item.code})',
              style: AppTypography.cardTitle.copyWith(fontSize: 14),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: remarksController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Clinical Remarks',
                hintText: 'Enter evaluation notes or clinical justification',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: targetStatus == 'CLEARED'
                  ? AppColors.successGreen
                  : AppColors.criticalRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(targetStatus == 'CLEARED' ? 'Mark Cleared' : 'Reject'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    setState(() => _isUpdating = true);
    try {
      final updated = await _service.updateOfferClearance(offer.id, {
        'requirementCode': item.code,
        'status': targetStatus,
        'clinicalRemarks': remarksController.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _clearance = updated;
        _isUpdating = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('${item.name} marked $targetStatus.'),
          backgroundColor: targetStatus == 'CLEARED'
              ? AppColors.successGreen
              : AppColors.criticalRed,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isUpdating = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.criticalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    final clearance = _clearance;
    final isGateOpen = offer != null && offer.isAcceptedAndValid;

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
          'Pre-Treatment Clearance',
          style: AppTypography.cardTitle.copyWith(fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Refresh',
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryPurple),
            onPressed: _loadData,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Unable to Load Clearance',
                  message: _error!,
                  buttonText: 'Retry',
                  onButtonPressed: _loadData,
                  isError: true,
                )
              : (offer == null || clearance == null)
                  ? const EmptyStateView(
                      icon: Icons.fact_check_outlined,
                      title: 'Clearance Unavailable',
                      message: 'No clearance record found for this offer.',
                    )
                  : RefreshIndicator(
                      onRefresh: _loadData,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                        children: [
                          if (!isGateOpen) ...[
                            _buildLockedBanner(offer),
                            const SizedBox(height: 16),
                          ],
                          _buildOverviewCard(clearance),
                          const SizedBox(height: 16),
                          if (clearance.requirements.isEmpty)
                            const EmptyStateView(
                              icon: Icons.checklist_rounded,
                              title: 'No Dynamic Requirements',
                              message:
                                  'No pre-treatment requirements are attached to this offer.',
                            )
                          else
                            ...clearance.requirements.map(
                              (req) => Padding(
                                padding: const EdgeInsets.only(bottom: 12),
                                child: _buildRequirementCard(req, isGateOpen),
                              ),
                            ),
                          if (isGateOpen) ...[
                            const SizedBox(height: 12),
                            AppButton(
                              text: 'Select Procedure Slot (Availability)',
                              icon: const Icon(
                                Icons.calendar_month_rounded,
                                color: Colors.white,
                                size: 20,
                              ),
                              onPressed: () => Navigator.pushNamed(
                                context,
                                AppRoutes.offerProcedureAvailability,
                                arguments: {
                                  'offerId': offer.id,
                                  'offer': offer,
                                  'clearance': clearance,
                                },
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
    );
  }

  Widget _buildLockedBanner(TreatmentOfferModel offer) {
    return AppCard(
      backgroundColor: AppColors.criticalBg,
      borderColor: AppColors.criticalRed.withValues(alpha: 0.35),
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          const Icon(Icons.lock_outline_rounded, color: AppColors.criticalRed),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Clearance updates are locked until the patient accepts the treatment offer (Status: ${offer.status}).',
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.criticalTextDark,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildOverviewCard(OfferClearanceModel clearance) {
    final effectiveStatus = clearance.effectiveOverallStatus;
    final severity = effectiveStatus == 'CLEARED'
        ? BadgeSeverity.success
        : (effectiveStatus == 'REJECTED'
            ? BadgeSeverity.critical
            : BadgeSeverity.warning);

    final pct = clearance.readinessPercentage.clamp(0, 100);

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Readiness Overview', style: AppTypography.cardTitle),
              const Spacer(),
              StatusBadge(
                label: effectiveStatus.replaceAll('_', ' '),
                severity: severity,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: LinearProgressIndicator(
                    value: pct / 100.0,
                    minHeight: 8,
                    backgroundColor: AppColors.surfacePillGray,
                    valueColor: AlwaysStoppedAnimation<Color>(
                      clearance.isCleared
                          ? AppColors.successGreen
                          : AppColors.primaryPurple,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Text(
                '$pct%',
                style: AppTypography.cardTitle.copyWith(
                  color: AppColors.deepPurpleText,
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            '${clearance.completedGatesCount} of ${clearance.totalGatesCount} requirements completed'
            '${clearance.pendingMandatoryCount > 0 ? ' • ${clearance.pendingMandatoryCount} mandatory pending' : ''}',
            style: AppTypography.bodySmall,
          ),
        ],
      ),
    );
  }

  Widget _buildRequirementCard(ClearanceRequirementItem req, bool isGateOpen) {
    final severity = req.isCleared
        ? BadgeSeverity.success
        : (req.isRejected ? BadgeSeverity.critical : BadgeSeverity.warning);

    return AppCard(
      padding: const EdgeInsets.all(16),
      leftAccentColor: req.isCleared
          ? AppColors.successGreen
          : (req.isRejected ? AppColors.criticalRed : AppColors.warningOrange),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  req.name,
                  style: AppTypography.cardTitle.copyWith(fontSize: 15),
                ),
              ),
              const SizedBox(width: 8),
              StatusBadge(label: req.status, severity: severity),
            ],
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              StatusBadge(label: req.code, severity: BadgeSeverity.neutral),
              StatusBadge(label: req.category, severity: BadgeSeverity.info),
              if (req.isMandatory)
                const StatusBadge(
                  label: 'MANDATORY',
                  severity: BadgeSeverity.critical,
                ),
            ],
          ),
          if (req.unmetReason != null && req.unmetReason!.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              req.unmetReason!,
              style: AppTypography.bodySmall.copyWith(
                color: AppColors.warningOrange,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (req.notes != null && req.notes!.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(req.notes!, style: AppTypography.bodySmall),
          ],
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              OutlinedButton(
                onPressed: (!isGateOpen || _isUpdating)
                    ? null
                    : () => _submitDecision(req, 'REJECTED'),
                style: OutlinedButton.styleFrom(
                  foregroundColor: AppColors.criticalRed,
                  side: BorderSide(
                    color: isGateOpen
                        ? AppColors.criticalRed
                        : AppColors.borderGray,
                  ),
                ),
                child: const Text('Reject'),
              ),
              const SizedBox(width: 10),
              ElevatedButton(
                onPressed: (!isGateOpen || _isUpdating)
                    ? null
                    : () => _submitDecision(req, 'CLEARED'),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.successGreen,
                  foregroundColor: Colors.white,
                ),
                child: const Text('Mark Cleared'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
