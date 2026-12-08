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

class DoctorProcedureBookingConfirmScreen extends StatefulWidget {
  final TreatmentOfferModel? initialOffer;
  final OfferClearanceModel? initialClearance;
  final DoctorAvailabilitySlot? initialSlot;
  final SlotHoldModel? initialHold;

  const DoctorProcedureBookingConfirmScreen({
    super.key,
    this.initialOffer,
    this.initialClearance,
    this.initialSlot,
    this.initialHold,
  });

  @override
  State<DoctorProcedureBookingConfirmScreen> createState() =>
      _DoctorProcedureBookingConfirmScreenState();
}

class _DoctorProcedureBookingConfirmScreenState
    extends State<DoctorProcedureBookingConfirmScreen> {
  final DoctorTreatmentOfferService _offerService =
      DoctorTreatmentOfferService();
  final AppointmentService _appointmentService = AppointmentService();
  final TextEditingController _notesController = TextEditingController();

  TreatmentOfferModel? _offer;
  OfferClearanceModel? _clearance;
  BoundFinancingModel? _financing;
  DoctorAvailabilitySlot? _slot;
  SlotHoldModel? _hold;
  OfferAppointmentItem? _confirmedAppointment;

  bool _isLoading = true;
  bool _isBooking = false;
  String? _error;
  String? _bookingError;
  bool _initialized = false;

  @override
  void dispose() {
    _notesController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadContext();
    }
  }

  Future<void> _loadContext() async {
    final args = ModalRoute.of(context)?.settings.arguments;
    TreatmentOfferModel? offer = widget.initialOffer;
    OfferClearanceModel? clearance = widget.initialClearance;
    DoctorAvailabilitySlot? slot = widget.initialSlot;
    SlotHoldModel? hold = widget.initialHold;
    String? offerId = offer?.id;

    if (args is Map) {
      if (args['offer'] is TreatmentOfferModel) {
        offer = args['offer'] as TreatmentOfferModel;
      }
      if (args['offerId'] != null) offerId ??= args['offerId'].toString();
      if (args['clearance'] is OfferClearanceModel) {
        clearance = args['clearance'] as OfferClearanceModel;
      }
      if (args['slot'] is DoctorAvailabilitySlot) {
        slot = args['slot'] as DoctorAvailabilitySlot;
      }
      if (args['hold'] is SlotHoldModel) {
        hold = args['hold'] as SlotHoldModel;
      }
    }

    if (offerId == null || offerId.isEmpty || slot == null) {
      setState(() {
        _isLoading = false;
        _error = 'Missing treatment offer or availability slot.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _error = null;
    });

    try {
      offer ??= await _offerService.getOfferById(offerId);
      clearance ??= await _offerService.getOfferClearance(offerId);
      BoundFinancingModel? fin;
      try {
        fin = await _offerService.getBoundFinancing(offerId);
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _offer = offer;
        _clearance = clearance;
        _financing = fin;
        _slot = slot;
        _hold = hold;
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

  Future<void> _confirmBooking() async {
    final offer = _offer;
    final slot = _slot;
    if (offer == null || slot == null || _isBooking) return;

    setState(() {
      _isBooking = true;
      _bookingError = null;
    });

    try {
      final facilityId = (slot.facilityId?.isNotEmpty == true)
          ? slot.facilityId!
          : offer.facilityId;
      final payload = <String, dynamic>{
        'treatmentOfferId': offer.id,
        'doctorProfileId': offer.doctorProfileId,
        'patientProfileId': offer.patientProfileId,
        if (facilityId.isNotEmpty) 'facilityId': facilityId,
        if (slot.id.isNotEmpty) 'slotId': slot.id,
        if (_hold != null && _hold!.holdId.isNotEmpty) 'holdId': _hold!.holdId,
        'appointmentDate': slot.slotDate,
        'startTime': slot.startTime,
        if (slot.endTime.isNotEmpty) 'endTime': slot.endTime,
        'durationMinutes': slot.durationMinutes,
        'type': 'IN_PERSON',
        'reason': offer.displayProcedureName,
        if (_notesController.text.trim().isNotEmpty)
          'notes': _notesController.text.trim(),
      };

      final booked = await _appointmentService.bookProcedureAppointment(payload);
      if (!mounted) return;
      setState(() {
        _confirmedAppointment = booked;
        _isBooking = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Procedure appointment booked successfully.'),
          backgroundColor: AppColors.successGreen,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isBooking = false;
        _bookingError = msg;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(msg),
          backgroundColor: AppColors.criticalRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    final slot = _slot;
    final clearance = _clearance;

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
          'Confirm Procedure Booking',
          style: AppTypography.cardTitle.copyWith(fontSize: 18),
        ),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? EmptyStateView(
                  icon: Icons.error_outline_rounded,
                  title: 'Cannot Review Booking',
                  message: _error!,
                  buttonText: 'Retry',
                  onButtonPressed: _loadContext,
                  isError: true,
                )
              : (offer == null || slot == null)
                  ? const EmptyStateView(
                      icon: Icons.event_busy_rounded,
                      title: 'Booking Details Missing',
                      message: 'Offer or slot information is unavailable.',
                    )
                  : _confirmedAppointment != null
                      ? _buildSuccessView(offer, _confirmedAppointment!)
                      : _buildReviewView(offer, slot, clearance),
    );
  }

  Widget _buildReviewView(
    TreatmentOfferModel offer,
    DoctorAvailabilitySlot slot,
    OfferClearanceModel? clearance,
  ) {
    final isClearanceCleared = clearance?.isCleared == true;
    final fin = _financing;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
      children: [
        if (!isClearanceCleared) ...[
          AppCard(
            backgroundColor: AppColors.warningBg,
            borderColor: AppColors.warningOrange.withValues(alpha: 0.4),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.warning_amber_rounded,
                    color: AppColors.warningOrange),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Pre-treatment clearance is ${clearance?.effectiveOverallStatus ?? 'PENDING'}. Booking requires CLEARED status.',
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.textPrimary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        if (_bookingError != null) ...[
          AppCard(
            backgroundColor: AppColors.criticalBg,
            borderColor: AppColors.criticalRed.withValues(alpha: 0.4),
            padding: const EdgeInsets.all(14),
            child: Row(
              children: [
                const Icon(Icons.error_outline_rounded,
                    color: AppColors.criticalRed),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    _bookingError!,
                    style: AppTypography.bodySmall.copyWith(
                      color: AppColors.criticalTextDark,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
        ],
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Selected Doctor Slot', style: AppTypography.cardTitle),
              const SizedBox(height: 10),
              _kv('Date', slot.slotDate),
              _kv('Time', '${slot.startTime} - ${slot.endTime}'),
              _kv('Duration', '${slot.durationMinutes} minutes'),
              _kv('Timezone', slot.timezone),
              if (_hold != null && _hold!.holdId.isNotEmpty)
                _kv('Slot Hold', 'Active (${_hold!.holdId})'),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Patient & Procedure', style: AppTypography.cardTitle),
              const SizedBox(height: 10),
              _kv(
                'Patient',
                offer.patientName?.isNotEmpty == true
                    ? offer.patientName!
                    : offer.patientProfileId,
              ),
              _kv('Procedure', offer.displayProcedureName),
              _kv('Offer Status', offer.status),
              _kv(
                'Net Payable',
                '${offer.currency} ${offer.netPayable.toStringAsFixed(2)}',
              ),
              if (fin != null)
                _kv('Financing Status', fin.displayVerificationStatus),
              if (clearance != null)
                Row(
                  children: [
                    SizedBox(
                      width: 125,
                      child: Text('Clearance Gate', style: AppTypography.bodySmall),
                    ),
                    StatusBadge(
                      label: clearance.effectiveOverallStatus,
                      severity: isClearanceCleared
                          ? BadgeSeverity.success
                          : BadgeSeverity.warning,
                    ),
                  ],
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        AppCard(
          padding: const EdgeInsets.all(16),
          child: TextField(
            controller: _notesController,
            maxLines: 2,
            decoration: const InputDecoration(
              labelText: 'Scheduling Notes (Optional)',
              hintText: 'Any peri-procedural or arrival instructions',
              border: OutlineInputBorder(),
            ),
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          text: _isBooking ? 'Booking Procedure...' : 'Confirm & Book Procedure',
          icon: const Icon(
            Icons.check_circle_outline_rounded,
            color: Colors.white,
            size: 20,
          ),
          onPressed: (_isBooking || !offer.isAcceptedAndValid)
              ? null
              : _confirmBooking,
        ),
      ],
    );
  }

  Widget _buildSuccessView(
    TreatmentOfferModel offer,
    OfferAppointmentItem appointment,
  ) {
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 24, 16, 40),
      children: [
        AppCard(
          leftAccentColor: AppColors.successGreen,
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.verified_rounded,
                    color: AppColors.successGreen,
                    size: 28,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Procedure Booked',
                      style: AppTypography.sectionTitle,
                    ),
                  ),
                  StatusBadge(
                    label: appointment.status,
                    severity: BadgeSeverity.success,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              if (appointment.appointmentNumber != null)
                _kv('Appointment #', appointment.appointmentNumber!),
              _kv('Date', appointment.appointmentDate),
              _kv(
                'Time',
                '${appointment.startTime}${appointment.endTime != null ? ' - ${appointment.endTime}' : ''}',
              ),
              _kv('Duration', '${appointment.durationMinutes} min'),
              _kv('Procedure', offer.displayProcedureName),
            ],
          ),
        ),
        const SizedBox(height: 20),
        AppButton(
          text: 'View Treatment Status & History',
          onPressed: () => Navigator.pushReplacementNamed(
            context,
            AppRoutes.offerStatusHistory,
            arguments: {'offerId': offer.id, 'offer': offer},
          ),
        ),
      ],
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
