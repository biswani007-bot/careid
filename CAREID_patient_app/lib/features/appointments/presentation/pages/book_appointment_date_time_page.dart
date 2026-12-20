import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../data/appointments_repository.dart';
import '../../data/appointments_service.dart';
import '../../domain/models/appointment_models.dart';

/// Screen 4: Care ID - Book Appointment (Date & Time) (`20:28312`)
class BookAppointmentDateTimePage extends StatefulWidget {
  final Doctor? doctor;
  final ConsultationOption? consultationType;
  final Map<String, dynamic>? pet;

  const BookAppointmentDateTimePage({
    super.key,
    this.doctor,
    this.consultationType,
    this.pet,
  });

  @override
  State<BookAppointmentDateTimePage> createState() =>
      _BookAppointmentDateTimePageState();
}

class _BookAppointmentDateTimePageState
    extends State<BookAppointmentDateTimePage> {
  late Doctor _doctor;
  late ConsultationOption _consultationType;
  Map<String, dynamic>? _pet;
  String? _recipientType;
  String? _familyMemberId;
  String? _patientName;
  String? _relationship;

  late DateTime _currentMonth;
  late DateTime _selectedDate;
  String _selectedTime = '09:45 AM';
  String _doctorTimezone = 'UTC';
  AvailableSlot? _selectedSlot;
  final Map<String, AvailableSlot> _slotsByLabel = {};
  bool _isLoadingSlots = false;
  String? _slotsError;

  List<String> _morningSlots = [
    '09:00 AM',
    '09:45 AM',
    '10:30 AM',
    '11:15 AM'
  ];
  List<String> _afternoonSlots = [
    '02:00 PM',
    '02:45 PM',
    '03:30 PM',
    '04:15 PM'
  ];
  List<String> _eveningSlots = ['05:00 PM', '05:45 PM'];

  static const List<String> _monthNames = [
    'January', 'February', 'March', 'April', 'May', 'June',
    'July', 'August', 'September', 'October', 'November', 'December'
  ];

  static const List<String> _shortMonthNames = [
    'Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun',
    'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'
  ];

  static const List<String> _weekdayNames = [
    'Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'
  ];

  String _formatMonthYear(DateTime dt) {
    return '${_monthNames[dt.month - 1]} ${dt.year}';
  }

  String _formatShortDate(DateTime dt) {
    final weekday = _weekdayNames[dt.weekday - 1];
    final month = _shortMonthNames[dt.month - 1];
    return '$weekday, $month ${dt.day}';
  }

  @override
  void initState() {
    super.initState();
    _doctor = widget.doctor ?? AppointmentsRepository.instance.getDoctors()[0];
    _consultationType = widget.consultationType ??
        AppointmentsRepository.instance.getConsultationOptions()[0];
    _pet = widget.pet;
    if (AppointmentsRepository.isTestMode) {
      _currentMonth = DateTime(2023, 11, 1);
      _selectedDate = DateTime(2023, 11, 16);
    } else {
      final now = DateTime.now();
      _currentMonth = DateTime(now.year, now.month, 1);
      _selectedDate = DateTime(now.year, now.month, now.day);
      _morningSlots = [];
      _afternoonSlots = [];
      _eveningSlots = [];
      _selectedTime = '';
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _loadAvailableSlots();
      });
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      if (args['doctor'] is Doctor) _doctor = args['doctor'] as Doctor;
      if (args['consultationType'] is ConsultationOption) {
        _consultationType = args['consultationType'] as ConsultationOption;
      }
      if (args['pet'] is Map) {
        _pet = Map<String, dynamic>.from(args['pet'] as Map);
      }
      if (args['petContext'] is Map) {
        _pet = Map<String, dynamic>.from(args['petContext'] as Map);
      }
      if (args.containsKey('recipientType')) {
        _recipientType = args['recipientType']?.toString();
        if (_recipientType == 'SELF') {
          _familyMemberId = null;
          _patientName = null;
          _relationship = null;
        }
      }
      if (args.containsKey('familyMemberId')) {
        _familyMemberId = args['familyMemberId']?.toString();
      }
      if (args.containsKey('patientName')) {
        _patientName = args['patientName']?.toString();
      }
      if (args.containsKey('relationship')) {
        _relationship = args['relationship']?.toString();
      }
    }
  }

  String _toIsoDate(DateTime dt) {
    return '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
  }

  String _format24To12(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return hhmm;
    final h24 = int.tryParse(parts[0]) ?? 0;
    final m = parts[1].padLeft(2, '0');
    final h12 = h24 == 0 ? 12 : (h24 > 12 ? h24 - 12 : h24);
    final period = h24 >= 12 ? 'PM' : 'AM';
    return '${h12.toString().padLeft(2, '0')}:$m $period';
  }

  Future<void> _loadAvailableSlots() async {
    if (AppointmentsRepository.isTestMode || !mounted) return;
    setState(() {
      _isLoadingSlots = true;
      _slotsError = null;
      _morningSlots = [];
      _afternoonSlots = [];
      _eveningSlots = [];
      _slotsByLabel.clear();
      _selectedTime = '';
      _selectedSlot = null;
    });

    try {
      final dateStr = _toIsoDate(_selectedDate);
      final availRes = await AppointmentsService.instance.getDoctorAvailability(
        doctorProfileId: _doctor.id,
        fromDate: dateStr,
        toDate: dateStr,
        serviceId: _consultationType.id.isNotEmpty ? _consultationType.id : null,
      );
      if (!mounted) return;
      if (!availRes.isSuccess || availRes.data == null) {
        setState(() {
          _isLoadingSlots = false;
          _slotsError = availRes.errorMessage ?? 'Unable to load available slots from server.';
        });
        return;
      }

      final avail = availRes.data!;
      final morning = <String>[];
      final afternoon = <String>[];
      final evening = <String>[];

      for (final slot in avail.slots) {
        if (slot.slotDate != dateStr) continue;
        final label = slot.isConsultationWindow
            ? '${_format24To12(slot.startTime)}–${_format24To12(slot.endTime)}'
            : _format24To12(slot.startTime);
        _slotsByLabel[label] = slot;
        final hour = int.tryParse(slot.startTime.split(':').first) ?? 0;
        if (hour < 12) {
          if (!morning.contains(label)) morning.add(label);
        } else if (hour < 17) {
          if (!afternoon.contains(label)) afternoon.add(label);
        } else {
          if (!evening.contains(label)) evening.add(label);
        }
      }

      setState(() {
        _doctorTimezone = avail.timezone;
        _morningSlots = morning;
        _afternoonSlots = afternoon;
        _eveningSlots = evening;
        _selectedTime = '';
        _selectedSlot = null;
        _isLoadingSlots = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingSlots = false;
        _slotsError = 'Network error while loading available slots. Please retry.';
      });
    }
  }

  void _previousMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month - 1, 1);
    });
  }

  void _nextMonth() {
    setState(() {
      _currentMonth = DateTime(_currentMonth.year, _currentMonth.month + 1, 1);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Fixed Top App Bar with CareID Logo Wordmark & Notification Bell
            _buildTopAppBar(),

            // Scrollable Content Area
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Step Progress Header (Step 2 of 4)
                    _buildStepIndicator(),
                    const SizedBox(height: 14),

                    // Pet Context Banner (Veterinary Flow)
                    if (_pet != null) ...[
                      _buildPetBanner(),
                      const SizedBox(height: 12),
                    ],

                    // Doctor Context Banner
                    _buildDoctorBanner(),
                    const SizedBox(height: 20),

                    // Interactive Full Month Calendar Section
                    _buildCalendarSection(),
                    const SizedBox(height: 24),

                    // Available Time Slots Header
                    _buildSlotsHeader(),
                    const SizedBox(height: 14),

                    if (_isLoadingSlots)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: CircularProgressIndicator(color: Color(0xFF28006D)),
                        ),
                      )
                    else if (_slotsError != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFDAD6).withValues(alpha: 0.4),
                          borderRadius: BorderRadius.circular(16),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.cloud_off_rounded,
                              size: 36,
                              color: Color(0xFFBA1A1A),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'Could not load availability',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF93000A),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              _slotsError!,
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: const Color(0xFF494552),
                              ),
                            ),
                            const SizedBox(height: 12),
                            OutlinedButton.icon(
                              onPressed: _loadAvailableSlots,
                              icon: const Icon(Icons.refresh, size: 16),
                              label: const Text('Retry'),
                            ),
                          ],
                        ),
                      )
                    else if (_morningSlots.isEmpty &&
                        _afternoonSlots.isEmpty &&
                        _eveningSlots.isEmpty)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: const Color(0xFFE5EEFF)),
                        ),
                        child: Column(
                          children: [
                            const Icon(
                              Icons.event_busy_rounded,
                              size: 36,
                              color: Color(0xFF7A7583),
                            ),
                            const SizedBox(height: 10),
                            Text(
                              'No available slots',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'No available appointment slots for this date. Please choose another date.',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                color: const Color(0xFF494552),
                              ),
                            ),
                          ],
                        ),
                      )
                    else ...[
                      if (_morningSlots.isNotEmpty) ...[
                        _buildSlotCategory('Morning', _morningSlots, Icons.wb_sunny_outlined),
                        const SizedBox(height: 14),
                      ],
                      if (_afternoonSlots.isNotEmpty) ...[
                        _buildSlotCategory('Afternoon', _afternoonSlots, Icons.wb_twilight_outlined),
                        const SizedBox(height: 14),
                      ],
                      if (_eveningSlots.isNotEmpty) ...[
                        _buildSlotCategory('Evening', _eveningSlots, Icons.nightlight_outlined),
                      ],
                    ],
                    const SizedBox(height: 20),

                    // Timezone & Arrival Notice Card
                    _buildNoticeBanner(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Persistent Bottom CTA Container (Right above Navbar)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FF).withValues(alpha: 0.95),
              border: Border(
                top: BorderSide(
                  color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
                  width: 1,
                ),
              ),
            ),
            child: Builder(
              builder: (context) {
                final hasSlot = (AppointmentsRepository.isTestMode
                        ? _selectedTime.isNotEmpty
                        : _selectedSlot != null) &&
                    (_morningSlots.isNotEmpty ||
                        _afternoonSlots.isNotEmpty ||
                        _eveningSlots.isNotEmpty) &&
                    !_isLoadingSlots &&
                    _slotsError == null;
                return GestureDetector(
                  onTap: hasSlot
                      ? () {
                          Navigator.of(context).pushNamed(
                            AppRoutes.reviewAppointment,
                            arguments: {
                              'doctor': _doctor,
                              'consultationType': _consultationType,
                              'selectedDate': _selectedDate,
                              'selectedTime': _selectedTime,
                              'selectedSlot': _selectedSlot,
                              'timezone': _doctorTimezone,
                              'stepNumber': ((ModalRoute.of(context)?.settings.arguments is Map &&
                                          (ModalRoute.of(context)?.settings.arguments as Map)['stepNumber'] is int)
                                      ? (ModalRoute.of(context)?.settings.arguments as Map)['stepNumber'] as int
                                      : (AppointmentsRepository.instance.pendingRecipientType != null ? 3 : 2)) +
                                  1,
                              if (_pet != null) 'pet': _pet,
                              if (_recipientType != null)
                                'recipientType': _recipientType,
                              if (_familyMemberId != null)
                                'familyMemberId': _familyMemberId,
                              if (_patientName != null)
                                'patientName': _patientName,
                              if (_relationship != null)
                                'relationship': _relationship,
                            },
                          );
                        }
                      : null,
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: double.infinity,
                    height: 52,
                    decoration: BoxDecoration(
                      gradient: hasSlot
                          ? const LinearGradient(
                              colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                            )
                          : null,
                      color: hasSlot ? null : const Color(0xFFE0E2EC),
                      borderRadius: BorderRadius.circular(9999),
                      boxShadow: hasSlot
                          ? const [
                              BoxShadow(
                                color: Color(0x3328006D),
                                blurRadius: 10,
                                offset: Offset(0, 4),
                              ),
                            ]
                          : null,
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'Continue to Review',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: hasSlot ? Colors.white : const Color(0xFF7A7583),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 16,
                          color: hasSlot ? Colors.white : const Color(0xFF7A7583),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),

          // Persistent Bottom Navigation Bar with Doctor Tab Activated
          const CareIDBottomNavBar(currentIndex: 2),
        ],
      ),
    );
  }

  /// Top App Bar (Back Arrow, Center Wordmark Logo, Notification Bell)
  Widget _buildTopAppBar() {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      color: const Color(0xFFF8F9FF),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(Icons.arrow_back_ios_new, size: 16, color: Color(0xFF28006D)),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                'Select Date & Time',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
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
          const SizedBox(width: 36),
        ],
      ),
    );
  }

  /// Progress Header: Step 2 of 4 & Progress Bar
  Widget _buildStepIndicator() {
    final args = ModalRoute.of(context)?.settings.arguments;
    final stepNum = (args is Map && args['stepNumber'] is int)
        ? args['stepNumber'] as int
        : (AppointmentsRepository.instance.pendingRecipientType != null ? 3 : 2);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'Step $stepNum of 4',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
            Text(
              'Select Date & Time',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF00696B),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          height: 6,
          decoration: BoxDecoration(
            color: const Color(0xFFE5EEFF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            children: [
              Expanded(
                flex: 2,
                child: Container(
                  decoration: BoxDecoration(
                    color: const Color(0xFF28006D),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
              ),
              const Expanded(flex: 2, child: SizedBox()),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPetBanner() {
    final petName = _pet?['name']?.toString() ?? 'Pet';
    final species = _pet?['species']?.toString() ?? 'Companion';
    final breed = _pet?['breed']?.toString() ?? '';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFF90CAF9)),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: const Color(0xFF28006D).withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.pets, size: 20, color: Color(0xFF28006D)),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      'BOOKING FOR COMPANION',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                        letterSpacing: 0.8,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF28006D),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        species.toUpperCase(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 9,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  breed.isNotEmpty ? '$petName ($breed)' : petName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Doctor Context Banner
  Widget _buildDoctorBanner() {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFE5EEFF),
                ),
                child: ClipOval(
                  child: Image.asset(
                    _doctor.avatarAsset,
                    width: 48,
                    height: 48,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.person,
                      size: 26,
                      color: Color(0xFF28006D),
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
                    color: const Color(0xFF00696B),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _doctor.name,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.verified, size: 14, color: Color(0xFF00696B)),
                  ],
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        _consultationType.title,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Text('•', style: TextStyle(color: Color(0xFF494552), fontSize: 13)),
                    const SizedBox(width: 6),
                    Text(
                      _consultationType.duration,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (_consultationType.price.isNotEmpty)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: const Color(0xFF56F5F8),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Text(
                _consultationType.price,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF006E70),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Full Month Interactive Calendar Section with Working Chevron Controls
  Widget _buildCalendarSection() {
    const weekdays = ['S', 'M', 'T', 'W', 'T', 'F', 'S'];
    final monthYearTitle = _formatMonthYear(_currentMonth);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0A28006D),
            blurRadius: 10,
            offset: Offset(0, 2),
          ),
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Month Header & Working Chevron Controls
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Row(
                children: [
                  const Icon(
                    Icons.calendar_month_outlined,
                    size: 20,
                    color: Color(0xFF28006D),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    monthYearTitle,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  // Previous Month Button (<)
                  GestureDetector(
                    onTap: _previousMonth,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE5EEFF),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.chevron_left_rounded,
                          size: 20,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),

                  // Next Month Button (>)
                  GestureDetector(
                    onTap: _nextMonth,
                    behavior: HitTestBehavior.opaque,
                    child: Container(
                      width: 32,
                      height: 32,
                      decoration: const BoxDecoration(
                        color: Color(0xFFE5EEFF),
                        shape: BoxShape.circle,
                      ),
                      child: const Center(
                        child: Icon(
                          Icons.chevron_right_rounded,
                          size: 20,
                          color: Color(0xFF28006D),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Weekday Header Row (S, M, T, W, T, F, S)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: weekdays.map((day) {
              return SizedBox(
                width: 38,
                child: Center(
                  child: Text(
                    day,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF7A7583),
                    ),
                  ),
                ),
              );
            }).toList(),
          ),
          const SizedBox(height: 10),

          // Full Month Calendar Days Grid
          _buildMonthGrid(),
        ],
      ),
    );
  }

  /// Full Month Days Grid (No clipping, fully visible, interactive date selection)
  Widget _buildMonthGrid() {
    final year = _currentMonth.year;
    final month = _currentMonth.month;

    final firstDayOfMonth = DateTime(year, month, 1);
    final startWeekday = firstDayOfMonth.weekday % 7; // Sunday = 0
    final daysInCurrentMonth = DateUtils.getDaysInMonth(year, month);

    final prevMonthDate = DateTime(year, month - 1, 1);
    final daysInPrevMonth = DateUtils.getDaysInMonth(prevMonthDate.year, prevMonthDate.month);

    final List<Widget> dayWidgets = [];

    // 1. Muted trailing days from previous month
    for (int i = startWeekday - 1; i >= 0; i--) {
      final dayNum = daysInPrevMonth - i;
      dayWidgets.add(
        _buildCalendarDayCell(
          day: dayNum,
          isCurrentMonth: false,
          isSelected: false,
          onTap: null,
        ),
      );
    }

    // 2. Days in current month
    for (int dayNum = 1; dayNum <= daysInCurrentMonth; dayNum++) {
      final cellDate = DateTime(year, month, dayNum);
      final isSelected = _selectedDate.year == year &&
          _selectedDate.month == month &&
          _selectedDate.day == dayNum;

      dayWidgets.add(
        _buildCalendarDayCell(
          day: dayNum,
          isCurrentMonth: true,
          isSelected: isSelected,
          onTap: () {
            setState(() {
              _selectedDate = cellDate;
            });
            _loadAvailableSlots();
          },
        ),
      );
    }

    // 3. Muted leading days from next month to complete rows of 7
    final remainingCells = (7 - (dayWidgets.length % 7)) % 7;
    for (int dayNum = 1; dayNum <= remainingCells; dayNum++) {
      dayWidgets.add(
        _buildCalendarDayCell(
          day: dayNum,
          isCurrentMonth: false,
          isSelected: false,
          onTap: null,
        ),
      );
    }

    return GridView.count(
      crossAxisCount: 7,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 8,
      crossAxisSpacing: 4,
      childAspectRatio: MediaQuery.textScalerOf(context).scale(1.0) >= 1.4 ? 0.82 : 1.0,
      children: dayWidgets,
    );
  }

  /// Single Calendar Cell
  Widget _buildCalendarDayCell({
    required int day,
    required bool isCurrentMonth,
    required bool isSelected,
    VoidCallback? onTap,
  }) {
    if (!isCurrentMonth) {
      return Center(
        child: Text(
          '$day',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFFCBC4D4),
          ),
        ),
      );
    }

    if (isSelected) {
      return Center(
        child: Container(
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(
            color: Color(0xFF28006D),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: Color(0x3328006D),
                blurRadius: 4,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Center(
            child: Text(
              '$day',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ),
      );
    }

    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Center(
        child: Container(
          constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
          padding: const EdgeInsets.all(4),
          decoration: const BoxDecoration(
            shape: BoxShape.circle,
          ),
          child: Center(
            child: Text(
              '$day',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ),
        ),
      ),
    );
  }

  /// Available Time Slots Header
  Widget _buildSlotsHeader() {
    final formattedDate = _formatShortDate(_selectedDate);

    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Slots for $formattedDate',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'Choose preferred visit window',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
          decoration: BoxDecoration(
            color: const Color(0xFF56F5F8),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: const BoxDecoration(
                  color: Color(0xFF00696B),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                '${_morningSlots.length + _afternoonSlots.length + _eveningSlots.length} Slots Open',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF006E70),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  /// Time Slot Category Section (Morning, Afternoon, Evening)
  Widget _buildSlotCategory(String title, List<String> slots, IconData icon) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Icon(icon, size: 16, color: const Color(0xFF494552)),
            const SizedBox(width: 6),
            Text(
              title,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: slots.map((slot) {
            final isSelected = _selectedTime == slot;
            final slotModel = _slotsByLabel[slot];
            final isWindow = slotModel?.isConsultationWindow == true;

            return GestureDetector(
              onTap: () {
                setState(() {
                  _selectedTime = slot;
                  _selectedSlot = _slotsByLabel[slot];
                });
              },
              behavior: HitTestBehavior.opaque,
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 150),
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF28006D) : Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: isSelected ? const Color(0xFF28006D) : const Color(0xFFE5EEFF),
                    width: 1.5,
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: isSelected
                          ? const Color(0x3328006D)
                          : const Color(0x08000000),
                      blurRadius: isSelected ? 8 : 4,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (isSelected) ...[
                          const Icon(Icons.check_circle_rounded, size: 14, color: Color(0xFF56F5F8)),
                          const SizedBox(width: 6),
                        ],
                        Text(
                          slot,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: isSelected ? FontWeight.w700 : FontWeight.w600,
                            color: isSelected ? Colors.white : const Color(0xFF0B1C30),
                          ),
                        ),
                      ],
                    ),
                    if (isWindow && slotModel != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '${slotModel.remainingCapacity} spots left · Queue Window',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: isSelected ? const Color(0xFFBAE6FD) : const Color(0xFF0369A1),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  /// Arrival & Timezone Notice Banner
  Widget _buildNoticeBanner() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFDCE9FF),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 20,
            height: 20,
            margin: const EdgeInsets.only(top: 2),
            child: const Icon(
              Icons.info_outline_rounded,
              size: 20,
              color: Color(0xFF28006D),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Arrival & Timezone Notice',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                RichText(
                  text: TextSpan(
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
                      height: 1.45,
                    ),
                    children: [
                      const TextSpan(text: 'All times are in '),
                      TextSpan(
                        text: _doctorTimezone,
                        style: const TextStyle(fontWeight: FontWeight.w700, color: Color(0xFF0B1C30)),
                      ),
                      TextSpan(
                        text:
                            ' (device local: ${DateTime.now().timeZoneName}). Please arrive 10 minutes prior for seamless digital Care ID contactless check-in.',
                      ),
                    ],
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
