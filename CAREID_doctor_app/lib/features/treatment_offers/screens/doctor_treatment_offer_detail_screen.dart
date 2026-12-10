import 'dart:io';
import 'package:flutter/material.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_typography.dart';
import '../../../core/widgets/app_card.dart';
import '../../../core/widgets/status_badge.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';
import 'treatment_offer_pdf_viewer_screen.dart';

class DoctorTreatmentOfferDetailScreen extends StatefulWidget {
  final String? offerId;

  const DoctorTreatmentOfferDetailScreen({super.key, this.offerId});

  @override
  State<DoctorTreatmentOfferDetailScreen> createState() =>
      _DoctorTreatmentOfferDetailScreenState();
}

class _DoctorTreatmentOfferDetailScreenState
    extends State<DoctorTreatmentOfferDetailScreen> {
  final DoctorTreatmentOfferService _service = DoctorTreatmentOfferService();

  TreatmentOfferModel? _offer;
  BoundFinancingModel? _financing;
  ClinicalReviewModel? _clinicalReview;
  bool _isLoading = true;
  bool _isBusy = false;
  String? _error;
  bool _initialized = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadDetails();
    }
  }

  String? _resolveOfferId() {
    if (widget.offerId != null && widget.offerId!.isNotEmpty) {
      return widget.offerId;
    }
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is String && args.isNotEmpty) return args;
    if (args is TreatmentOfferModel) return args.id;
    if (args is Map) {
      if (args['offerId'] != null) return args['offerId'].toString();
      if (args['id'] != null) return args['id'].toString();
      if (args['offer'] is TreatmentOfferModel) {
        return (args['offer'] as TreatmentOfferModel).id;
      }
    }
    return null;
  }

  Future<void> _loadDetails() async {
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
      BoundFinancingModel? fin;
      ClinicalReviewModel? rev;
      try {
        fin = await _service.getBoundFinancing(id);
      } catch (_) {}
      try {
        rev = await _service.getClinicalReview(id);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _offer = offer;
        _financing = fin;
        _clinicalReview = rev;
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

  Future<void> _editDraft() async {
    final offer = _offer;
    if (offer == null) return;
    await Navigator.pushNamed(
      context,
      AppRoutes.treatmentOfferCreate,
      arguments: {'offerId': offer.id, 'offer': offer},
    );
    if (mounted) _loadDetails();
  }

  Future<void> _cancelOffer() async {
    final offer = _offer;
    if (offer == null || _isBusy) return;
    final reasonController = TextEditingController();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Cancel Treatment Offer'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Provide a clinical justification for cancelling this treatment proposal:',
              style: TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: reasonController,
              maxLines: 3,
              decoration: const InputDecoration(
                hintText: 'e.g. Patient clinical condition changed',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Keep Offer'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.criticalRed,
              foregroundColor: Colors.white,
            ),
            onPressed: () {
              if (reasonController.text.trim().length < 5) {
                ScaffoldMessenger.of(ctx).showSnackBar(
                  const SnackBar(
                    content: Text('Please enter at least 5 characters.'),
                  ),
                );
                return;
              }
              Navigator.pop(ctx, true);
            },
            child: const Text('Cancel Offer'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    final reason = reasonController.text.trim();
    setState(() => _isBusy = true);
    try {
      await _service.cancelOffer(
        offer.id,
        cancellationReason: reason,
        expectedVersion: offer.version,
      );
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Treatment offer cancelled.')),
      );
      await _loadDetails();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.criticalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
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
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          _offer?.offerNumber.isNotEmpty == true
              ? _offer!.offerNumber
              : 'Treatment Offer',
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, color: AppColors.primaryPurple),
            onPressed: _loadDetails,
          ),
        ],
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? _buildError()
              : _offer == null
                  ? const Center(child: Text('Offer not found'))
                  : RefreshIndicator(
                      onRefresh: _loadDetails,
                      child: ListView(
                        padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
                        children: [
                          _buildStatusBanner(_offer!),
                          const SizedBox(height: 16),
                          _buildSectionCard(
                            title: 'Clinical Proposal',
                            children: [
                              _kv('Procedure', _offer!.displayProcedureName),
                              if (_offer!.displayProcedureCode.isNotEmpty)
                                _kv('CPT Code', _offer!.displayProcedureCode),
                              _kv('Patient',
                                  _offer!.patientName ?? _offer!.patientProfileId),
                              if (_offer!.facilityName != null &&
                                  _offer!.facilityName!.isNotEmpty)
                                _kv('Facility', _offer!.facilityName!),
                              _kv('Indication', _offer!.clinicalIndication),
                              if (_offer!.clinicalNotes != null &&
                                  _offer!.clinicalNotes!.isNotEmpty)
                                _kv('Clinical Remarks', _offer!.clinicalNotes!),
                              if (_offer!.termsAndConditions != null &&
                                  _offer!.termsAndConditions!.isNotEmpty)
                                _kv('Terms', _offer!.termsAndConditions!),
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildSectionCard(
                            title: 'Pricing & Financing',
                            children: [
                              _kv('Gross Estimate',
                                  '${_offer!.currency} ${_offer!.grossEstimate.toStringAsFixed(2)}'),
                              _kv('Hospital Discount',
                                  '- ${_offer!.currency} ${_offer!.discountAmount.toStringAsFixed(2)}'),
                              const Divider(height: 20),
                              _kv(
                                'Net Payable',
                                '${_offer!.currency} ${_offer!.netPayable.toStringAsFixed(2)}',
                                highlight: true,
                              ),
                              _kv(
                                'Payment Mode',
                                _offer!.financingEligible
                                    ? 'Healthcare Financing (${_offer!.recommendedTenureMonths ?? 12} months)'
                                    : 'Full Payment (Prompt Cash)',
                              ),
                              if (_financing != null) ...[
                                _kv('Financing Partner', _financing!.partnerName),
                                Row(
                                  children: [
                                    const SizedBox(
                                      width: 120,
                                      child: Text(
                                        'Verification',
                                        style: TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontSize: 13,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ),
                                    StatusBadge(
                                      label: _financing!.displayVerificationStatus,
                                      severity: _financing!.isApproved
                                          ? BadgeSeverity.success
                                          : (_financing!.isPendingVerification
                                              ? BadgeSeverity.warning
                                              : BadgeSeverity.neutral),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 8),
                                if (_financing!.monthlyEstimatedEmi != null)
                                  _kv('Est. Monthly EMI',
                                      '${_offer!.currency} ${_financing!.monthlyEstimatedEmi!.toStringAsFixed(2)}/mo'),
                              ],
                            ],
                          ),
                          const SizedBox(height: 16),
                          _buildSectionCard(
                            title: 'Lifecycle & Timestamps',
                            children: [
                              _kv('Status', _offer!.status),
                              _kv('Version', 'v${_offer!.version}'),
                              _kv('Valid Until', _formatTs(_offer!.validUntil)),
                              if (_offer!.dispatchedAt != null)
                                _kv('Dispatched At',
                                    _formatTs(_offer!.dispatchedAt!)),
                              if (_offer!.patientViewedAt != null)
                                _kv('Patient Viewed',
                                    _formatTs(_offer!.patientViewedAt!)),
                              if (_offer!.patientRespondedAt != null)
                                _kv(
                                  _offer!.isAccepted
                                      ? 'Accepted At'
                                      : 'Responded At',
                                  _formatTs(_offer!.patientRespondedAt!),
                                  highlight: _offer!.isAccepted,
                                ),
                              if (_offer!.patientResponseNotes != null &&
                                  _offer!.patientResponseNotes!.isNotEmpty)
                                _kv('Patient Notes',
                                    _offer!.patientResponseNotes!),
                              if (_offer!.cancellationReason != null &&
                                  _offer!.cancellationReason!.isNotEmpty)
                                _kv('Cancellation Reason',
                                    _offer!.cancellationReason!),
                              if (_clinicalReview != null)
                                _kv('Clinical Review',
                                    _clinicalReview!.status),
                            ],
                          ),
                          if (_offer!.history.isNotEmpty) ...[
                            const SizedBox(height: 16),
                            _buildSectionCard(
                              title: 'Audit History',
                              children: _offer!.history.map((h) {
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 10),
                                  child: Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      const Icon(Icons.circle,
                                          size: 8,
                                          color: AppColors.primaryPurple),
                                      const SizedBox(width: 10),
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Text(
                                              '${h.action} (${h.newStatus})',
                                              style: const TextStyle(
                                                fontFamily: 'Plus Jakarta Sans',
                                                fontSize: 13,
                                                fontWeight: FontWeight.w600,
                                              ),
                                            ),
                                            if (h.notes != null &&
                                                h.notes!.isNotEmpty)
                                              Text(
                                                h.notes!,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppColors.textSecondary,
                                                ),
                                              ),
                                            Text(
                                              _formatTs(h.createdAt),
                                              style: const TextStyle(
                                                fontSize: 11,
                                                color: AppColors.textMuted,
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ],
                          const SizedBox(height: 16),
                          _buildPostAcceptanceSection(_offer!),
                          const SizedBox(height: 24),
                          if (_offer!.isDraft) ...[
                            ElevatedButton.icon(
                              onPressed: _isBusy ? null : _editDraft,
                              icon: const Icon(Icons.edit_outlined),
                              label: const Text('Edit & Dispatch Draft'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryPurple,
                                foregroundColor: Colors.white,
                                minimumSize: const Size(double.infinity, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                            ),
                            const SizedBox(height: 12),
                          ],
                          if (_offer!.isDraft ||
                              _offer!.status.toUpperCase() == 'DISPATCHED' ||
                              _offer!.status.toUpperCase() ==
                                  'PATIENT_REVIEWING')
                            OutlinedButton.icon(
                              onPressed: _isBusy ? null : _cancelOffer,
                              icon: const Icon(Icons.cancel_outlined,
                                  color: AppColors.criticalRed),
                              label: const Text(
                                'Cancel Treatment Offer',
                                style: TextStyle(color: AppColors.criticalRed),
                              ),
                              style: OutlinedButton.styleFrom(
                                side: const BorderSide(
                                    color: AppColors.criticalRed),
                                minimumSize: const Size(double.infinity, 48),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(24),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
    );
  }

  Future<void> _handleOfferPdfAction({required bool viewInApp}) async {
    final offer = _offer;
    if (offer == null || _isBusy || !offer.isAcceptedAndValid) return;

    setState(() => _isBusy = true);
    try {
      final bytes = await _service.downloadOfferPdfBytes(offer.id);
      if (!mounted) return;
      if (viewInApp) {
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => TreatmentOfferPdfViewerScreen(
              offerNumber: offer.offerNumber,
              pdfBytes: bytes,
            ),
          ),
        );
      } else {
        final dir = await getApplicationDocumentsDirectory();
        final safeRef = offer.offerNumber.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '');
        final file = File('${dir.path}/careid-treatment-offer-$safeRef.pdf');
        await file.writeAsBytes(bytes, flush: true);
        if (!mounted) return;
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Downloaded careid-treatment-offer-$safeRef.pdf'),
            backgroundColor: const Color(0xFF00696B),
            action: SnackBarAction(
              label: 'Share / Open',
              textColor: Colors.white,
              onPressed: () {
                Printing.sharePdf(
                  bytes: bytes,
                  filename: 'careid-treatment-offer-$safeRef.pdf',
                );
              },
            ),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: AppColors.criticalRed,
        ),
      );
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Widget _buildPostAcceptanceSection(TreatmentOfferModel offer) {
    final gateOpen = offer.isAcceptedAndValid;

    return _buildSectionCard(
      title: 'Treatment Offer Document',
      children: [
        if (!gateOpen)
          Container(
            margin: const EdgeInsets.only(bottom: 12),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: AppColors.warningBg,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warningOrange.withValues(alpha: 0.35),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.lock_outline_rounded,
                  color: AppColors.warningOrange,
                  size: 20,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Available after patient accepts this treatment offer (Current status: ${offer.status}).',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _buildWorkflowActionTile(
          icon: Icons.picture_as_pdf_outlined,
          title: 'View Treatment Offer PDF',
          subtitle: 'Open official CareID clinician treatment offer summary',
          enabled: gateOpen && !_isBusy,
          onTap: () => _handleOfferPdfAction(viewInApp: true),
        ),
        const SizedBox(height: 10),
        _buildWorkflowActionTile(
          icon: Icons.download_rounded,
          title: 'Download Treatment Offer PDF',
          subtitle: 'Save or share authoritative PDF copy to your device',
          enabled: gateOpen && !_isBusy,
          onTap: () => _handleOfferPdfAction(viewInApp: false),
        ),
      ],
    );
  }

  Widget _buildWorkflowActionTile({
    required IconData icon,
    required String title,
    required String subtitle,
    required bool enabled,
    required VoidCallback onTap,
  }) {
    return AppCard(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      borderRadius: 14,
      backgroundColor:
          enabled ? AppColors.surfaceWhite : AppColors.surfacePillGray,
      borderColor:
          enabled ? AppColors.purpleBorder : AppColors.borderSubtle,
      onTap: enabled ? onTap : null,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: enabled ? AppColors.purpleSurface : AppColors.surfaceMuted,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              enabled ? icon : Icons.lock_outline_rounded,
              size: 20,
              color: enabled ? AppColors.primaryPurple : AppColors.textMuted,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: AppTypography.cardTitle.copyWith(
                    fontSize: 14,
                    color: enabled ? AppColors.textPrimary : AppColors.textMuted,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: AppTypography.bodySmall.copyWith(
                    color: enabled ? AppColors.textSecondary : AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          Icon(
            Icons.chevron_right_rounded,
            color: enabled ? AppColors.primaryPurple : AppColors.textMuted,
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBanner(TreatmentOfferModel offer) {
    final isAcc = offer.isAccepted;
    final isBad = offer.isCancelled || offer.isDeclined || offer.isExpired;
    final color = isAcc
        ? AppColors.successGreen
        : (isBad ? AppColors.criticalRed : AppColors.primaryPurple);
    final bg = isAcc
        ? AppColors.successBg
        : (isBad ? AppColors.criticalBg : AppColors.purpleSurface);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: color.withValues(alpha: 0.3)),
      ),
      child: Row(
        children: [
          Icon(
            isAcc
                ? Icons.verified_rounded
                : (isBad ? Icons.cancel_rounded : Icons.assignment_outlined),
            color: color,
            size: 28,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Status: ${offer.status}',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w800,
                    color: color,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  offer.isAccepted && offer.patientRespondedAt != null
                      ? 'Ratified & accepted by patient on ${_formatTs(offer.patientRespondedAt!)}'
                      : (offer.dispatchedAt != null
                          ? 'Dispatched on ${_formatTs(offer.dispatchedAt!)}'
                          : 'Draft created ${_formatTs(offer.createdAt)}'),
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard({
    required String title,
    required List<Widget> children,
  }) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.surfaceWhite,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.borderSubtle),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: AppColors.deepPurpleText,
            ),
          ),
          const SizedBox(height: 12),
          ...children,
        ],
      ),
    );
  }

  Widget _kv(String label, String value, {bool highlight = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 120,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: highlight ? 15 : 13,
                fontWeight: highlight ? FontWeight.w800 : FontWeight.w600,
                color: highlight
                    ? AppColors.deepPurpleText
                    : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildError() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(Icons.error_outline,
                size: 48, color: AppColors.criticalRed),
            const SizedBox(height: 12),
            Text(_error ?? 'Error loading offer', textAlign: TextAlign.center),
            const SizedBox(height: 16),
            ElevatedButton(onPressed: _loadDetails, child: const Text('Retry')),
          ],
        ),
      ),
    );
  }

  String _formatTs(String iso) {
    if (iso.length >= 16) {
      return '${iso.substring(0, 10)} ${iso.substring(11, 16)}';
    }
    return iso;
  }
}
