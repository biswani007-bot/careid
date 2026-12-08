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

class DoctorProcedureAvailabilityScreen extends StatefulWidget {
  final String? offerId;
  final TreatmentOfferModel? initialOffer;
  final OfferClearanceModel? initialClearance;

  const DoctorProcedureAvailabilityScreen({
    super.key,
    this.offerId,
    this.initialOffer,
    this.initialClearance,
  });

  @override
  State<DoctorProcedureAvailabilityScreen> createState() =>
      _DoctorProcedureAvailabilityScreenState();
}

class _DoctorProcedureAvailabilityScreenState
    extends State<DoctorProcedureAvailabilityScreen> {
  final DoctorTreatmentOfferService _offerService =
      DoctorTreatmentOfferService();
  final AppointmentService _appointmentService = AppointmentService();

  TreatmentOfferModel? _offer;
  OfferClearanceModel? _clearance;
  DoctorAvailabilityResponse? _availability;
  String? _selectedDate;
  DoctorAvailabilitySlot? _selectedSlot;

  bool _isLoading = true;
  bool _isCreatingHold = false;
  String? _error;
  bool _initialized = false;

  late DateTime _fromDate;
  late DateTime _toDate;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _fromDate = DateTime(now.year, now.month, now.day);
    _toDate = _fromDate.add(const Duration(days: 14));
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _loadData();
    }
  }

  String _formatDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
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

  OfferClearanceModel? _resolveInitialClearance() {
    if (widget.initialClearance != null) return widget.initialClearance;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['clearance'] is OfferClearanceModel) {
      return args['clearance'] as OfferClearanceModel;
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
      final offer = _resolveInitialOffer() ?? await _offerService.getOfferById(id);
      OfferClearanceModel? clearance = _resolveInitialClearance();
      if (clearance == null) {
        try {
          clearance = await _offerService.getOfferClearance(id);
        } catch (_) {}
      }

      final availability = await _appointmentService.getDoctorAvailability(
        offer.doctorProfileId,
        fromDate: _formatDate(_fromDate),
        toDate: _formatDate(_toDate),
        facilityId: offer.facilityId.isNotEmpty ? offer.facilityId : null,
      );

      if (!mounted) return;
      final dates = availability.availableDates.isNotEmpty
          ? availability.availableDates
          : availability.slots.map((s) => s.slotDate).toSet().toList()..sort();

      setState(() {
        _offer = offer;
        _clearance = clearance;
        _availability = availability;
        _selectedDate =
            dates.isNotEmpty ? (dates.contains(_selectedDate) ? _selectedDate : dates.first) : null;
        _selectedSlot = null;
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

  Future<void> _pickDateRange() async {
    final picked = await showDateRangePicker(
      context: context,
      firstDate: DateTime.now(),
      lastDate: DateTime.now().add(const Duration(days: 120)),
      initialDateRange: DateTimeRange(start: _fromDate, end: _toDate),
    );
    if (picked != null) {
      setState(() {
        _fromDate = picked.start;
        _toDate = picked.end;
      });
      _loadData();
    }
  }

  Future<void> _proceedToConfirm() async {
    final offer = _offer;
    final slot = _selectedSlot;
    if (offer == null || slot == null || !offer.isAcceptedAndValid || _isCreatingHold) {
      return;
    }

    setState(() => _isCreatingHold = true);
    SlotHoldModel? hold;
    try {
      final facilityId = (slot.facilityId?.isNotEmpty == true)
          ? slot.facilityId!
          : offer.facilityId;
      if (facilityId.isNotEmpty && slot.id.isNotEmpty) {
        hold = await _appointmentService.createSlotHold(
          facilityId: facilityId,
          slotId: slot.id,
          procedureCategory: offer.procedureCategory,
        );
      }
    } catch (_) {
      // Hold is optional if backend slot booking directly validates slotId.
    }

    if (!mounted) return;
    setState(() => _isCreatingHold = false);

    await Navigator.pushNamed(
      context,
      AppRoutes.offerBookingConfirm,
      arguments: {
        'offerId': offer.id,
        'offer': offer,
        'clearance': _clearance,
        'slot': slot,
        'hold': hold,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    final availability = _availability;
    final isGateOpen = offer != null && offer.isAcceptedAndValid;

    final dates = availability == null
        ? <String>[]
        : (availability.availableDates.isNotEmpty
            ? availability.availableDates
            : (availability.slots.map((s) => s.slotDate).toSet().toList()
              ..sort()));

    final filteredSlots = (availability?.slots ?? [])
        .where((s) => _selectedDate == null || s.slotDate == _selectedDate)
        .toList();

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
          'Doctor Availability',
          style: AppTypography.cardTitle.copyWith(fontSize: 18),
        ),
        actions: [
          IconButton(
            tooltip: 'Select Date Range',
            icon: const Icon(Icons.date_range_rounded, color: AppColors.primaryPurple),
            onPressed: _pickDateRange,
          ),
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
                  title: 'Unable to Load Availability',
                  message: _error!,
                  buttonText: 'Retry',
                  onButtonPressed: _loadData,
                  isError: true,
                )
              : offer == null
                  ? const EmptyStateView(
                      icon: Icons.event_busy_rounded,
                      title: 'Offer Not Found',
                      message: 'Unable to locate this treatment offer.',
                    )
                  : Column(
                      children: [
                        if (!isGateOpen)
                          Padding(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                            child: AppCard(
                              backgroundColor: AppColors.criticalBg,
                              borderColor:
                                  AppColors.criticalRed.withValues(alpha: 0.35),
                              padding: const EdgeInsets.all(12),
                              child: Row(
                                children: [
                                  const Icon(Icons.lock_outline_rounded,
                                      color: AppColors.criticalRed),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Procedure booking is locked until the patient accepts this offer (${offer.status}).',
                                      style: AppTypography.bodySmall.copyWith(
                                        color: AppColors.criticalTextDark,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        _buildDateSelectorHeader(dates),
                        Expanded(
                          child: filteredSlots.isEmpty
                              ? EmptyStateView(
                                  icon: Icons.event_busy_outlined,
                                  title: 'No Available Slots',
                                  message:
                                      'No open doctor availability slots were found between ${_formatDate(_fromDate)} and ${_formatDate(_toDate)}. Try selecting another date range.',
                                  buttonText: 'Change',
                                  onButtonPressed: _pickDateRange,
                                )
                              : ListView.separated(
                                  padding:
                                      const EdgeInsets.fromLTRB(16, 12, 16, 100),
                                  itemCount: filteredSlots.length,
                                  separatorBuilder: (_, _) =>
                                      const SizedBox(height: 10),
                                  itemBuilder: (context, index) =>
                                      _buildSlotCard(filteredSlots[index], isGateOpen),
                                ),
                        ),
                        if (_selectedSlot != null && isGateOpen)
                          Container(
                            padding: const EdgeInsets.fromLTRB(16, 12, 16, 20),
                            decoration: const BoxDecoration(
                              color: AppColors.surfaceWhite,
                              border: Border(
                                top: BorderSide(color: AppColors.borderSubtle),
                              ),
                            ),
                            child: AppButton(
                              text: _isCreatingHold
                                  ? 'Holding Slot...'
                                  : 'Review & Confirm Booking',
                              onPressed:
                                  _isCreatingHold ? null : _proceedToConfirm,
                            ),
                          ),
                      ],
                    ),
    );
  }

  Widget _buildDateSelectorHeader(List<String> dates) {
    return Container(
      width: double.infinity,
      color: AppColors.surfaceWhite,
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                'Window: ${_formatDate(_fromDate)} to ${_formatDate(_toDate)}',
                style: AppTypography.bodySmall.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const Spacer(),
              if (_availability?.timezone != null)
                StatusBadge(
                  label: _availability!.timezone,
                  severity: BadgeSeverity.info,
                ),
            ],
          ),
          if (dates.isNotEmpty) ...[
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: dates.map((d) {
                  final selected = d == _selectedDate;
                  return Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(d),
                      selected: selected,
                      selectedColor: AppColors.primaryPurple,
                      backgroundColor: AppColors.surfacePillGray,
                      labelStyle: TextStyle(
                        color: selected ? Colors.white : AppColors.textPrimary,
                        fontWeight: FontWeight.w600,
                        fontSize: 12,
                      ),
                      onSelected: (_) => setState(() {
                        _selectedDate = d;
                        _selectedSlot = null;
                      }),
                    ),
                  );
                }).toList(),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildSlotCard(DoctorAvailabilitySlot slot, bool isGateOpen) {
    final isSelected = _selectedSlot?.id == slot.id;
    return AppCard(
      onTap: isGateOpen
          ? () => setState(() => _selectedSlot = slot)
          : null,
      borderColor: isSelected ? AppColors.primaryPurple : AppColors.borderGray,
      backgroundColor:
          isSelected ? AppColors.purpleSurface.withValues(alpha: 0.35) : AppColors.surfaceWhite,
      padding: const EdgeInsets.all(14),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: isSelected
                  ? AppColors.primaryPurple
                  : AppColors.purpleSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(
              Icons.schedule_rounded,
              color: isSelected ? Colors.white : AppColors.primaryPurple,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${slot.startTime} - ${slot.endTime}',
                  style: AppTypography.cardTitle.copyWith(fontSize: 15),
                ),
                const SizedBox(height: 2),
                Text(
                  '${slot.slotDate} • ${slot.durationMinutes} min • ${slot.timezone}',
                  style: AppTypography.bodySmall,
                ),
              ],
            ),
          ),
          StatusBadge(
            label: slot.status,
            severity: BadgeSeverity.success,
          ),
        ],
      ),
    );
  }
}
