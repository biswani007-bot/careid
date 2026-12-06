import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Dynamic implementation of "Care ID Doctor - Reschedule Appointment"
/// Backed by live backend appointments & reschedule mutation.
class RescheduleAppointmentScreen extends StatefulWidget {
  final Appointment? appointmentArg;

  const RescheduleAppointmentScreen({super.key, this.appointmentArg});

  @override
  State<RescheduleAppointmentScreen> createState() =>
      _RescheduleAppointmentScreenState();
}

class _RescheduleAppointmentScreenState
    extends State<RescheduleAppointmentScreen> {
  late DateTime _focusedMonth;
  late DateTime _selectedDate;
  String _selectedTimeSlot = '';
  bool _isLoadingSlots = false;
  bool _isSubmitting = false;
  String? _slotsError;

  Set<String> _bookedSlotsForSelectedDate = {};
  List<String> _availableSlots = [];
  List<String> _allSlotsForSelectedDate = [];
  String _scheduleTimezone = '';

  String _selectedReason = 'Clinical Schedule Adjustment';
  final List<String> _clinicalReasons = [
    'Clinical Schedule Adjustment',
    'Clinic Equipment Maintenance',
    'Patient Mutual Request',
    'Schedule Rebalance',
  ];

  late final TextEditingController _remarksController;
  bool _initializedFromArg = false;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _focusedMonth = DateTime(now.year, now.month);
    _selectedDate = DateTime(now.year, now.month, now.day).add(const Duration(days: 1));
    _remarksController = TextEditingController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromArg) {
      _initializedFromArg = true;
      final apt = _resolveAppointment(context);
      if (apt != null && apt.date.isNotEmpty) {
        final parsed = DateTime.tryParse(apt.date);
        if (parsed != null) {
          _selectedDate = parsed;
          _focusedMonth = DateTime(parsed.year, parsed.month);
        }
      }
      _loadBookedSlotsForDate(_selectedDate);
    }
  }

  @override
  void dispose() {
    _remarksController.dispose();
    super.dispose();
  }

  Appointment? _resolveAppointment(BuildContext context) {
    if (widget.appointmentArg != null) return widget.appointmentArg;
    final arg = ModalRoute.of(context)?.settings.arguments;
    if (arg is Appointment) return arg;
    return null;
  }

  Future<void> _loadBookedSlotsForDate(DateTime date) async {
    setState(() {
      _isLoadingSlots = true;
      _slotsError = null;
    });
    try {
      final dateStr = DateFormat('yyyy-MM-dd').format(date);
      final res = await AppointmentService().getMyScheduleSlots(
        fromDate: dateStr,
        toDate: dateStr,
      );
      final rawSlots = (res['slots'] as List?) ?? [];
      final tz = res['timezone']?.toString() ?? '';

      final all = <String>[];
      final booked = <String>{};
      final available = <String>[];

      for (final s in rawSlots) {
        if (s is! Map) continue;
        final slotDate = s['slotDate']?.toString() ?? '';
        if (!slotDate.startsWith(dateStr)) continue;
        final status = (s['status']?.toString() ?? '').toUpperCase();
        final startTime = s['startTime']?.toString() ?? '';
        if (startTime.isEmpty) continue;
        final label = _formatTo12Hour(startTime);
        if (!all.contains(label)) {
          all.add(label);
        }
        if (status == 'AVAILABLE') {
          if (!available.contains(label)) {
            available.add(label);
          }
        } else {
          booked.add(label);
        }
      }

      if (mounted) {
        setState(() {
          _scheduleTimezone = tz;
          _allSlotsForSelectedDate = all;
          _bookedSlotsForSelectedDate = booked;
          _availableSlots = available;
          if (_selectedTimeSlot.isEmpty || !available.contains(_selectedTimeSlot)) {
            _selectedTimeSlot = available.isNotEmpty ? available.first : '';
          }
          _isLoadingSlots = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _allSlotsForSelectedDate = [];
          _bookedSlotsForSelectedDate = {};
          _availableSlots = [];
          _selectedTimeSlot = '';
          _isLoadingSlots = false;
          _slotsError = 'Failed to load availability: $e';
        });
      }
    }
  }

  String _formatTo12Hour(String time24) {
    final parts = time24.split(':');
    if (parts.length < 2) return time24;
    final hour = int.tryParse(parts[0]) ?? 9;
    final min = int.tryParse(parts[1]) ?? 0;
    final dt = DateTime(2026, 1, 1, hour, min);
    return DateFormat('hh:mm a').format(dt);
  }

  String _to24Hour(String time12) {
    try {
      final dt = DateFormat('hh:mm a').parse(time12);
      return DateFormat('HH:mm').format(dt);
    } catch (_) {
      return '10:30';
    }
  }

  Future<void> _submitReschedule(Appointment apt) async {
    if (_selectedTimeSlot.isEmpty || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
    });

    final newDateStr = DateFormat('yyyy-MM-dd').format(_selectedDate);
    final newStartTime = _to24Hour(_selectedTimeSlot);
    final reasonText = _remarksController.text.trim().isNotEmpty
        ? '$_selectedReason - ${_remarksController.text.trim()}'
        : _selectedReason;

    try {
      await AppointmentService().rescheduleAppointment(
        apt.id,
        appointmentDate: newDateStr,
        startTime: newStartTime,
        durationMinutes: 30,
        reason: reasonText,
      );

      if (!mounted) return;
      final updatedApt = apt.copyWith(
        date: DateFormat('MMM d, yyyy').format(_selectedDate),
        time: _selectedTimeSlot,
        status: 'rescheduled',
        notes: reasonText,
      );
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.rescheduleSuccess,
        arguments: updatedApt,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not reschedule appointment: $e'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final apt = _resolveAppointment(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: _buildTopAppBar(context),
      bottomNavigationBar: const AppBottomNav(currentIndex: 2),
      body: apt == null
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(24.0),
                child: Text(
                  'No appointment selected for rescheduling.',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
            )
          : SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 120),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCurrentAppointmentCard(apt),
                  const SizedBox(height: 16),
                  _buildCalendarCard(),
                  const SizedBox(height: 16),
                  _buildTimeSlotsCard(),
                  const SizedBox(height: 16),
                  _buildReasonCard(),
                  const SizedBox(height: 16),
                  _buildTransitionSummaryCard(apt),
                  const SizedBox(height: 24),
                  _buildActionDeck(context, apt),
                ],
              ),
            ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return AppBar(
      backgroundColor: Colors.white,
      elevation: 0.5,
      leading: IconButton(
        icon: const Icon(Icons.arrow_back, color: Color(0xFF191C1D)),
        onPressed: () => Navigator.pop(context),
      ),
      title: const Text(
        'Reschedule Appointment',
        style: TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 18,
          fontWeight: FontWeight.w700,
          color: Color(0xFF191C1D),
        ),
      ),
    );
  }

  Widget _buildCurrentAppointmentCard(Appointment apt) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDEEEF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'CURRENT APPOINTMENT',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: Color(0xFF7A7583),
              letterSpacing: 0.8,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            apt.patient.name,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${apt.date} • ${apt.time} (${apt.type})',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              color: Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalendarCard() {
    final daysInMonth = DateUtils.getDaysInMonth(_focusedMonth.year, _focusedMonth.month);
    final firstWeekday = DateTime(_focusedMonth.year, _focusedMonth.month, 1).weekday; // 1=Mon..7=Sun
    final leadingEmpty = firstWeekday % 7; // Sunday=0
    final monthLabel = DateFormat('MMMM yyyy').format(_focusedMonth);
    final today = DateTime.now();
    final todayMidnight = DateTime(today.year, today.month, today.day);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDEEEF)),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              IconButton(
                icon: const Icon(Icons.chevron_left_rounded),
                onPressed: () {
                  setState(() {
                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month - 1);
                  });
                },
              ),
              Text(
                monthLabel,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF191C1D),
                ),
              ),
              IconButton(
                icon: const Icon(Icons.chevron_right_rounded),
                onPressed: () {
                  setState(() {
                    _focusedMonth = DateTime(_focusedMonth.year, _focusedMonth.month + 1);
                  });
                },
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: const ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                .map((d) => SizedBox(
                      width: 36,
                      child: Center(
                        child: Text(
                          d,
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF7A7583),
                          ),
                        ),
                      ),
                    ))
                .toList(),
          ),
          const SizedBox(height: 8),
          GridView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: 7,
              mainAxisSpacing: 6,
              crossAxisSpacing: 4,
            ),
            itemCount: leadingEmpty + daysInMonth,
            itemBuilder: (context, idx) {
              if (idx < leadingEmpty) return const SizedBox.shrink();
              final day = idx - leadingEmpty + 1;
              final cellDate = DateTime(_focusedMonth.year, _focusedMonth.month, day);
              final isPast = cellDate.isBefore(todayMidnight);
              final isSelected = _selectedDate.year == cellDate.year &&
                  _selectedDate.month == cellDate.month &&
                  _selectedDate.day == cellDate.day;

              return GestureDetector(
                onTap: isPast
                    ? null
                    : () {
                        setState(() {
                          _selectedDate = cellDate;
                        });
                        _loadBookedSlotsForDate(cellDate);
                      },
                child: Container(
                  decoration: BoxDecoration(
                    color: isSelected
                        ? const Color(0xFF5B14B8)
                        : Colors.transparent,
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: Text(
                    '$day',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                      color: isPast
                          ? const Color(0xFFCBC4D4)
                          : (isSelected ? Colors.white : const Color(0xFF191C1D)),
                    ),
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildTimeSlotsCard() {
    final dateTitle = DateFormat('EEEE, MMM d').format(_selectedDate);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDEEEF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            _scheduleTimezone.isNotEmpty
                ? 'Available Slots for $dateTitle ($_scheduleTimezone)'
                : 'Available Slots for $dateTitle',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 12),
          if (_isLoadingSlots)
            const Center(
              child: Padding(
                padding: EdgeInsets.all(16.0),
                child: CircularProgressIndicator(color: Color(0xFF5B14B8)),
              ),
            )
          else if (_slotsError != null)
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  _slotsError!,
                  style: const TextStyle(color: Color(0xFFBA1A1A), fontSize: 13),
                ),
                const SizedBox(height: 8),
                TextButton(
                  onPressed: () => _loadBookedSlotsForDate(_selectedDate),
                  child: const Text('Retry'),
                ),
              ],
            )
          else if (_availableSlots.isEmpty)
            const Text(
              'No available slots for this date.',
              style: TextStyle(color: Color(0xFF7A7583), fontSize: 13),
            )
          else
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: _allSlotsForSelectedDate.map((slot) {
                final isBooked = _bookedSlotsForSelectedDate.contains(slot);
                final isSelected = _selectedTimeSlot == slot;
                return ChoiceChip(
                  label: Text(slot),
                  selected: isSelected,
                  onSelected: isBooked
                      ? null
                      : (_) {
                          setState(() {
                            _selectedTimeSlot = slot;
                          });
                        },
                  selectedColor: const Color(0xFF5B14B8),
                  labelStyle: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    color: isBooked
                        ? const Color(0xFF9E9E9E)
                        : (isSelected ? Colors.white : const Color(0xFF191C1D)),
                  ),
                );
              }).toList(),
            ),
        ],
      ),
    );
  }

  Widget _buildReasonCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFEDEEEF)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Reschedule Reason',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 10),
          DropdownButtonFormField<String>(
            initialValue: _selectedReason,
            decoration: InputDecoration(
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
              contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            ),
            items: _clinicalReasons
                .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                .toList(),
            onChanged: (val) {
              if (val != null) setState(() => _selectedReason = val);
            },
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _remarksController,
            maxLines: 2,
            decoration: InputDecoration(
              hintText: 'Optional notes for patient & care team...',
              border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTransitionSummaryCard(Appointment apt) {
    final proposedDate = DateFormat('EEE, MMM d, yyyy').format(_selectedDate);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF5F3FF),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Schedule Transition Summary',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('Previous Slot', style: TextStyle(color: Color(0xFF7A7583))),
              Text(
                '${apt.date} • ${apt.time}',
                style: const TextStyle(fontWeight: FontWeight.w600, color: Color(0xFF191C1D)),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text('New Proposed Slot', style: TextStyle(color: Color(0xFF7A7583))),
              Text(
                _selectedTimeSlot.isNotEmpty
                    ? '$proposedDate • $_selectedTimeSlot'
                    : 'Select a slot',
                style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF5B14B8)),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActionDeck(BuildContext context, Appointment apt) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GestureDetector(
          onTap: (_selectedTimeSlot.isEmpty || _isSubmitting)
              ? null
              : () => _submitReschedule(apt),
          child: Container(
            height: 56,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
              ),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Center(
              child: _isSubmitting
                  ? const CircularProgressIndicator(color: Colors.white)
                  : const Text(
                      'Confirm Reschedule',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
            ),
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton(
          onPressed: _isSubmitting ? null : () => Navigator.pop(context),
          style: OutlinedButton.styleFrom(
            minimumSize: const Size.fromHeight(48),
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
          ),
          child: const Text(
            'Cancel & Keep Current Slot',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.w600,
              color: Color(0xFF28006D),
            ),
          ),
        ),
      ],
    );
  }
}
