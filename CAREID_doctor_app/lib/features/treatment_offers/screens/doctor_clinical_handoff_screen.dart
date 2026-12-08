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

class DoctorClinicalHandoffScreen extends StatefulWidget {
  final String? offerId;
  final TreatmentOfferModel? initialOffer;

  const DoctorClinicalHandoffScreen({
    super.key,
    this.offerId,
    this.initialOffer,
  });

  @override
  State<DoctorClinicalHandoffScreen> createState() =>
      _DoctorClinicalHandoffScreenState();
}

class _DoctorClinicalHandoffScreenState
    extends State<DoctorClinicalHandoffScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  final TextEditingController _handoffNotesController = TextEditingController();
  final TextEditingController _preOpController = TextEditingController();
  final TextEditingController _allergyController = TextEditingController();
  String _priority = 'ELECTIVE';

  TreatmentOfferModel? _offer;
  ClinicalHandoffModel? _handoff;
  BoundFinancingModel? _financing;
  bool _isLoading = true;
  bool _isSubmitting = false;
  String? _error;
  bool _initialized = false;

  @override
  void dispose() {
    _handoffNotesController.dispose();
    _preOpController.dispose();
    _allergyController.dispose();
    super.dispose();
  }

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
      ClinicalHandoffModel? handoff;
      BoundFinancingModel? financing;

      try {
        handoff = await _service.getClinicalHandoff(id);
      } catch (_) {}

      try {
        financing = await _service.getBoundFinancing(id);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _offer = offer;
        _handoff = handoff;
        _financing = financing;
        _priority = handoff?.procedurePriority ?? 'ELECTIVE';
        _handoffNotesController.text = handoff?.handoffNotes ?? '';
        _preOpController.text = handoff?.preOpInstructions ?? '';
        _allergyController.text = handoff?.allergyAlerts ?? '';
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

  Future<void> _submitHandoff() async {
    final offer = _offer;
    if (offer == null || !offer.isAcceptedAndValid || _isSubmitting) return;

    setState(() => _isSubmitting = true);
    try {
      final updated = await _service.recordClinicalHandoff(offer.id, {
        'clinicalSummary': offer.clinicalIndication,
        'handoffNotes': _handoffNotesController.text.trim(),
        'procedurePriority': _priority,
        'preOpInstructions': _preOpController.text.trim(),
        'allergyAlerts': _allergyController.text.trim(),
      });
      if (!mounted) return;
      setState(() {
        _handoff = updated;
        _isSubmitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Clinical handoff recorded successfully.'),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSubmitting = false);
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
          'Clinical Handoff',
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
                  title: 'Unable to Load Handoff',
                  message: _error!,
                  buttonText: 'Retry',
                  onButtonPressed: _loadData,
                  isError: true,
                )
              : offer == null
                  ? const EmptyStateView(
                      icon: Icons.assignment_late_outlined,
                      title: 'Offer Not Found',
                      message: 'Unable to find this treatment offer.',
                    )
                  : ListView(
                      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                      children: [
                        if (!isGateOpen) ...[
                          _buildLockedBanner(offer),
                          const SizedBox(height: 16),
                        ],
                        _buildSummaryCard(offer),
                        const SizedBox(height: 16),
                        _buildFinancingCard(offer),
                        const SizedBox(height: 16),
                        _buildHandoffFormCard(isGateOpen),
                        const SizedBox(height: 20),
                        AppButton(
                          text: _isSubmitting
                              ? 'Recording Handoff...'
                              : (_handoff?.handoffRecorded == true
                                  ? 'Update Clinical Handoff'
                                  : 'Submit Clinical Handoff'),
                          icon: const Icon(
                            Icons.assignment_turned_in_rounded,
                            color: Colors.white,
                            size: 20,
                          ),
                          onPressed:
                              (!isGateOpen || _isSubmitting) ? null : _submitHandoff,
                        ),
                        if (isGateOpen) ...[
                          const SizedBox(height: 12),
                          AppButton(
                            text: 'Proceed to Pre-Treatment Clearance',
                            isSecondary: true,
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.offerClearance,
                              arguments: {'offerId': offer.id, 'offer': offer},
                            ),
                          ),
                        ],
                      ],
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
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Clinical Handoff Locked',
                  style: AppTypography.cardTitle.copyWith(
                    color: AppColors.criticalTextDark,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Patient acceptance is required before recording clinical handoff (Current status: ${offer.status}).',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.criticalTextDark,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard(TreatmentOfferModel offer) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                offer.offerNumber.isNotEmpty ? offer.offerNumber : offer.id,
                style: AppTypography.bodySmall.copyWith(
                  color: AppColors.primaryPurple,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const Spacer(),
              StatusBadge(
                label: _handoff?.handoffRecorded == true
                    ? 'Handoff Recorded'
                    : 'Handoff Pending',
                severity: _handoff?.handoffRecorded == true
                    ? BadgeSeverity.success
                    : BadgeSeverity.warning,
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(offer.displayProcedureName, style: AppTypography.cardTitle),
          const SizedBox(height: 6),
          _kv(
            'Patient',
            offer.patientName?.isNotEmpty == true
                ? offer.patientName!
                : offer.patientProfileId,
          ),
          if (offer.procedures.isNotEmpty)
            _kv(
              'Procedures',
              offer.procedures
                  .map((p) => '${p.procedureName} (${p.procedureCode})')
                  .join(', '),
            ),
          _kv('Clinical Indication', offer.clinicalIndication),
          if (_handoff?.recordedAt != null)
            _kv('Last Recorded', _handoff!.recordedAt!),
        ],
      ),
    );
  }

  Widget _buildFinancingCard(TreatmentOfferModel offer) {
    final fin = _financing;
    final BadgeSeverity severity;
    final String label;

    if (!offer.financingEligible && fin == null) {
      severity = BadgeSeverity.info;
      label = 'Full Payment';
    } else if (fin == null) {
      severity = BadgeSeverity.warning;
      label = 'Financing Pending';
    } else if (fin.isApproved) {
      severity = BadgeSeverity.success;
      label = fin.displayVerificationStatus;
    } else if (fin.isPendingVerification) {
      severity = BadgeSeverity.warning;
      label = fin.displayVerificationStatus;
    } else {
      severity = BadgeSeverity.neutral;
      label = fin.displayVerificationStatus;
    }

    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text('Financing Verification', style: AppTypography.cardTitle),
              const Spacer(),
              StatusBadge(label: label, severity: severity),
            ],
          ),
          const SizedBox(height: 10),
          if (fin != null) ...[
            _kv('Partner', fin.partnerName),
            _kv('Backend Status', fin.status),
            if (fin.monthlyEstimatedEmi != null)
              _kv(
                'Est. EMI',
                '${offer.currency} ${fin.monthlyEstimatedEmi!.toStringAsFixed(2)}/mo',
              ),
            if (fin.isPendingVerification)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(
                  'Financing verification is still pending review and has not been approved yet.',
                  style: AppTypography.bodySmall.copyWith(
                    color: AppColors.warningOrange,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
          ] else
            Text(
              offer.financingEligible
                  ? 'Financing selected; awaiting partner binding/verification.'
                  : 'Prompt cash / direct settlement.',
              style: AppTypography.bodyMedium,
            ),
        ],
      ),
    );
  }

  Widget _buildHandoffFormCard(bool enabled) {
    return AppCard(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text('Handoff & Pre-Op Details', style: AppTypography.cardTitle),
          const SizedBox(height: 12),
          Text('Procedure Priority', style: AppTypography.labelUppercase),
          const SizedBox(height: 8),
          Row(
            children: ['ELECTIVE', 'URGENT'].map((p) {
              final selected = _priority == p;
              return Padding(
                padding: const EdgeInsets.only(right: 10),
                child: ChoiceChip(
                  label: Text(p),
                  selected: selected,
                  selectedColor: p == 'URGENT'
                      ? AppColors.criticalRed
                      : AppColors.primaryPurple,
                  labelStyle: TextStyle(
                    color: selected ? Colors.white : AppColors.textPrimary,
                    fontWeight: FontWeight.w600,
                  ),
                  onSelected: enabled
                      ? (_) => setState(() => _priority = p)
                      : null,
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _handoffNotesController,
            enabled: enabled,
            maxLines: 3,
            decoration: const InputDecoration(
              labelText: 'Clinical Handoff Notes',
              hintText: 'Key clinical risks, peri-procedural notes, care team briefing',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _preOpController,
            enabled: enabled,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'NPO / Pre-Op Instructions',
              hintText: 'e.g. NPO after midnight, hold anticoagulants 48h prior',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _allergyController,
            enabled: enabled,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Allergy Alerts',
              hintText: 'e.g. Contrast dye allergy, Penicillin, or NKDA',
              border: OutlineInputBorder(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _kv(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(label, style: AppTypography.bodySmall),
          ),
          Expanded(
            child: Text(
              value,
              style: AppTypography.bodyMedium.copyWith(
                color: AppColors.textPrimary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
