import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../data/appointments_repository.dart';
import '../../domain/models/appointment_models.dart';
import '../../data/appointments_service.dart';
import '../../utils/appointment_time_formatter.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../../core/session/session_manager.dart';
import '../../../profile/data/demo_patient_profile_store.dart';

/// Screen 5: Care ID - Review Appointment (`20:28595`)
class ReviewAppointmentPage extends StatefulWidget {
  final Doctor? doctor;
  final ConsultationOption? consultationType;
  final DateTime? appointmentDate;
  final String? timeSlot;
  final Map<String, dynamic>? pet;

  const ReviewAppointmentPage({
    super.key,
    this.doctor,
    this.consultationType,
    this.appointmentDate,
    this.timeSlot,
    this.pet,
  });

  @override
  State<ReviewAppointmentPage> createState() => _ReviewAppointmentPageState();
}

class _ReviewAppointmentPageState extends State<ReviewAppointmentPage> {
  late Doctor _doctor;
  late ConsultationOption _consultationType;
  late DateTime _appointmentDate;
  late String _timeSlot;
  Map<String, dynamic>? _pet;
  String? _recipientType;
  String? _familyMemberId;
  String? _patientName;
  String? _relationship;
  AvailableSlot? _selectedSlot;
  String _timezone = 'UTC';
  bool _isBooking = false;

  @override
  void initState() {
    super.initState();
    final docs = AppointmentsRepository.instance.getDoctors();
    _doctor = widget.doctor ??
        (docs.isNotEmpty
            ? docs.first
            : const Doctor(
                id: '',
                name: 'Not provided',
                specialty: '',
                category: '',
                clinic: '',
                address: '',
                avatarAsset: '',
                bio: '',
              ));
    final docTz = _doctor.facilityInfo?.timezone?.trim();
    _timezone = (docTz != null && docTz.isNotEmpty) ? docTz : 'UTC';

    final opts = AppointmentsRepository.instance.getConsultationOptions();
    _consultationType = widget.consultationType ??
        (opts.isNotEmpty
            ? opts.first
            : const ConsultationOption(
                id: '',
                title: 'Consultation',
                description: '',
                duration: '30 min',
                price: '',
                iconSvg: 'assets/icons/book_type_in_person.svg',
              ));
    _appointmentDate =
        widget.appointmentDate ?? DateTime.now().add(const Duration(days: 1));
    _timeSlot = widget.timeSlot ?? '';
    _pet = widget.pet;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rawArgs = ModalRoute.of(context)?.settings.arguments;
    if (rawArgs is Map) {
      final args = Map<String, dynamic>.from(rawArgs);
      if (args['doctor'] is Doctor) {
        _doctor = args['doctor'] as Doctor;
        final docTz = _doctor.facilityInfo?.timezone?.trim();
        if (docTz != null && docTz.isNotEmpty && _timezone == 'UTC') {
          _timezone = docTz;
        }
      }
      if (args['consultationType'] is ConsultationOption) {
        _consultationType = args['consultationType'] as ConsultationOption;
      }
      if (args['selectedDate'] is DateTime) {
        _appointmentDate = args['selectedDate'] as DateTime;
      } else if (args['appointmentDate'] is DateTime) {
        _appointmentDate = args['appointmentDate'] as DateTime;
      }
      if (args['selectedTime'] is String) {
        _timeSlot = args['selectedTime'] as String;
      } else if (args['timeSlot'] is String) {
        _timeSlot = args['timeSlot'] as String;
      }
      if (args['selectedSlot'] is AvailableSlot) {
        _selectedSlot = args['selectedSlot'] as AvailableSlot;
      }
      if (args['timezone'] is String &&
          (args['timezone'] as String).trim().isNotEmpty) {
        _timezone = (args['timezone'] as String).trim();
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
      } else {
        _recipientType ??= AppointmentsRepository.instance.pendingRecipientType;
      }
      if (args.containsKey('familyMemberId')) {
        _familyMemberId = args['familyMemberId']?.toString();
      } else if (_recipientType == 'FAMILY_MEMBER') {
        _familyMemberId ??= AppointmentsRepository.instance.pendingFamilyMemberId;
      }
      if (args.containsKey('patientName')) {
        _patientName = args['patientName']?.toString();
      } else if (_recipientType == 'FAMILY_MEMBER') {
        _patientName ??= AppointmentsRepository.instance.pendingPatientName;
      }
      if (args.containsKey('relationship')) {
        _relationship = args['relationship']?.toString();
      } else if (_recipientType == 'FAMILY_MEMBER') {
        _relationship ??= AppointmentsRepository.instance.pendingRelationship;
      }
    }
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

            // Scrollable Content
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Step Progress Indicator: STEP 3 OF 4
                    _buildStepIndicator(),
                    const SizedBox(height: 14),

                    // Reassuring Notice Banner
                    _buildNoticeBanner(),
                    const SizedBox(height: 16),

                    // Summary Card 1: Doctor Profile & Facility
                    _buildDoctorSummaryCard(),
                    const SizedBox(height: 14),

                    // Summary Card 2: Schedule & Consultation
                    _buildAppointmentTimeCard(),
                    const SizedBox(height: 14),

                    // Summary Card 3: Patient & Clinical Context
                    _buildPatientContextCard(),
                    const SizedBox(height: 14),

                    // Summary Card 4: Insurance & Estimated Copay
                    _buildInsurancePaymentCard(),
                    const SizedBox(height: 14),

                    // Fast Check-In Protocol Banner
                    _buildFastCheckInBanner(),
                    const SizedBox(height: 14),

                    // Cancellation & Policy Card
                    _buildPolicyCard(),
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
          // Persistent Bottom Actions Panel
          _buildBottomBar(),

          // Persistent Locked 5-Tab Bottom Navigation Bar with Doctor Tab Activated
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
        children: [
          Expanded(
            child: Row(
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
                Flexible(
                  child: Text(
                    'Review Appointment',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 20,
                  fit: BoxFit.contain,
                  errorBuilder: (_, _, _) => const SizedBox(),
                ),
              ],
            ),
          ),
          const SizedBox(width: 12),
        ],
      ),
    );
  }

  /// Progress Tracker: STEP 3 OF 4 • Verify Booking
  Widget _buildStepIndicator() {
    final args = ModalRoute.of(context)?.settings.arguments;
    final stepNum = (args is Map && args['stepNumber'] is int)
        ? args['stepNumber'] as int
        : (AppointmentsRepository.instance.pendingRecipientType != null ? 4 : 3);
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Flexible(
              child: Text(
                'STEP $stepNum OF 4',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                  letterSpacing: 0.7,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Text(
                'Verify Booking',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.end,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 6,
          decoration: BoxDecoration(
            color: const Color(0xFFDCE9FF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: FractionallySizedBox(
            alignment: Alignment.centerLeft,
            widthFactor: 0.75,
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFF28006D),
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
          ),
        ),
      ],
    );
  }

  String get _effectiveClinicName {
    final svcFacility = _consultationType.facilityName?.trim() ?? '';
    if (svcFacility.isNotEmpty) return svcFacility;
    final docClinic = _doctor.clinic.trim();
    if (docClinic.isNotEmpty) return docClinic;
    return 'Clinic not provided';
  }

  String get _effectiveClinicAddress {
    final docAddr = _doctor.address.trim();
    if (docAddr.isNotEmpty && docAddr != _doctor.clinic.trim()) {
      return docAddr;
    }
    final facAddr = _doctor.facilityInfo?.displayAddress.trim() ?? '';
    if (facAddr.isNotEmpty) return facAddr;
    return 'Address not provided';
  }

  /// Reassuring Notice Banner
  Widget _buildNoticeBanner() {
    final targetName = _effectiveClinicName == 'Clinic not provided'
        ? _doctor.name
        : _effectiveClinicName;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 20, color: Color(0xFF28006D)),
          const SizedBox(width: 10),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: const Color(0xFF494552),
                  height: 1.45,
                ),
                children: [
                  const TextSpan(text: 'Please review your consultation details before confirming with '),
                  TextSpan(
                    text: targetName,
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0B1C30),
                    ),
                  ),
                  const TextSpan(text: '.'),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Summary Card 1: Doctor Profile & Facility
  Widget _buildDoctorSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: const BoxDecoration(
                      shape: BoxShape.circle,
                      color: Color(0xFFDCE9FF),
                    ),
                    child: ClipOval(
                      child: CareIDAvatarImage(
                        avatarUrl: (_doctor.profilePhotoUrl?.isNotEmpty == true)
                            ? _doctor.profilePhotoUrl
                            : _doctor.avatarAsset,
                        width: 56,
                        height: 56,
                        fit: BoxFit.cover,
                      ),
                    ),
                  ),
                  Positioned(
                    bottom: -2,
                    right: -2,
                    child: Container(
                      padding: const EdgeInsets.all(2),
                      decoration: const BoxDecoration(
                        color: Color(0xFF56F5F8),
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.check, size: 12, color: Color(0xFF004F51)),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _doctor.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _doctor.specialty.trim().isNotEmpty
                          ? _doctor.specialty
                          : 'Not provided',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFF0F1F5)),
          const SizedBox(height: 12),
          Row(
            children: [
              const Icon(Icons.local_hospital_outlined, size: 16, color: Color(0xFF28006D)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _effectiveClinicName,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF494552)),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _effectiveClinicAddress,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFF5AF8FB).withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.verified, size: 13, color: Color(0xFF004F51)),
                const SizedBox(width: 4),
                Flexible(
                  child: Text(
                    'Care ID Verified Provider',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF004F51),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Summary Card 2: Schedule & Consultation
  Widget _buildAppointmentTimeCard() {
    final startUtc = AppointmentTimeFormatter.parseStartInstantUtc(
      startAtUtc: _selectedSlot?.startAtUtc != null
          ? DateTime.tryParse(_selectedSlot!.startAtUtc!)
          : null,
      appointmentDateStr: _selectedSlot?.slotDate,
      appointmentDate: _appointmentDate,
      startTime: _selectedSlot?.startTime ??
          (_timeSlot.trim().isNotEmpty ? _timeSlot : null),
      timezone: _timezone,
    );
    final endUtc = AppointmentTimeFormatter.parseEndInstantUtc(
      endAtUtc: _selectedSlot?.endAtUtc != null
          ? DateTime.tryParse(_selectedSlot!.endAtUtc!)
          : null,
      startUtc: startUtc,
      appointmentDateStr: _selectedSlot?.slotDate,
      appointmentDate: _appointmentDate,
      endTime: _selectedSlot?.endTime,
      timezone: _timezone,
      durationMinutes: _consultationType.durationMinutes,
    );

    final dateLabel = startUtc != null
        ? AppointmentTimeFormatter.formatFullDate(startUtc, timezone: _timezone)
        : AppointmentTimeFormatter.formatFullDate(_appointmentDate);

    final String timeSubtitle;
    if (startUtc != null &&
        (_timeSlot.trim().isNotEmpty || _selectedSlot != null)) {
      final rangeStr = AppointmentTimeFormatter.formatTimeRange(
        startUtc,
        endUtc,
        timezone: _timezone,
        durationMinutes: _consultationType.durationMinutes,
      );
      final tzLabel =
          AppointmentTimeFormatter.formatTimezoneLabel(startUtc, _timezone);
      timeSubtitle = '$rangeStr • ${_consultationType.duration} • $tzLabel';
    } else if (_timeSlot.trim().isNotEmpty) {
      timeSubtitle = '$_timeSlot • ${_consultationType.duration} ($_timezone)';
    } else {
      timeSubtitle = '${_consultationType.duration} ($_timezone)';
    }

    final localEquivalent = (startUtc != null &&
            (_timeSlot.trim().isNotEmpty || _selectedSlot != null))
        ? AppointmentTimeFormatter.formatLocalEquivalentIfDifferent(
            startUtc,
            _timezone,
          )
        : null;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'APPOINTMENT TIME',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF494552),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Edit Schedule',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    const SizedBox(width: 4),
                    const Icon(Icons.edit, size: 14, color: Color(0xFF00696B)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFD3E4FE),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Center(
                    child: Icon(Icons.calendar_month, size: 20, color: Color(0xFF28006D)),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        dateLabel,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        timeSubtitle,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF494552),
                        ),
                      ),
                      if (localEquivalent != null) ...[
                        const SizedBox(height: 2),
                        Text(
                          localEquivalent,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF00696B),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.medical_services_outlined, size: 16, color: Color(0xFF494552)),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Consultation Type',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE8DDFF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    _consultationType.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Summary Card 3: Patient & Clinical Context
  Widget _buildPatientContextCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  _pet != null ? 'PATIENT & COMPANION CONTEXT' : 'PATIENT & CLINICAL CONTEXT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF494552),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.shield_outlined, size: 16, color: Color(0xFF00696B)),
            ],
          ),
          const SizedBox(height: 12),
          if (_pet != null) ...[
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFF90CAF9)),
              ),
              child: Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFF28006D).withValues(alpha: 0.1),
                      shape: BoxShape.circle,
                    ),
                    child: const Center(
                      child: Icon(Icons.pets, size: 24, color: Color(0xFF28006D)),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              _pet!['name']?.toString() ?? 'Pet',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: const Color(0xFF28006D),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                (_pet!['species']?.toString() ?? 'COMPANION').toUpperCase(),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 10,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          [
                            if (_pet!['breed'] != null && _pet!['breed'].toString().isNotEmpty) _pet!['breed'].toString(),
                            if (_pet!['gender'] != null && _pet!['gender'].toString().isNotEmpty) _pet!['gender'].toString(),
                            if (_pet!['weight'] != null) '${_pet!['weight']} kg',
                          ].join(' • '),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Text(
              'REGISTERED GUARDIAN & OWNER',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 10,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF7A7583),
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(height: 4),
          ],
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) {
                          final prof = DemoPatientProfileStore.instance.currentProfile;
                          final guardianName = prof.fullName.trim().isNotEmpty
                              ? prof.fullName.trim()
                              : 'CareID Patient';
                          final isFamilyBooking =
                              _pet == null && _recipientType == 'FAMILY_MEMBER';
                          final familySubjectName = (_patientName ?? '').trim();
                          final displayName = isFamilyBooking && familySubjectName.isNotEmpty
                              ? familySubjectName
                              : guardianName;
                          final rel = (_relationship ?? '').trim();
                          final pid = SessionManager.instance.patientId.trim();
                          final cid = isFamilyBooking
                              ? (rel.isNotEmpty ? 'FAMILY MEMBER • $rel' : 'FAMILY MEMBER')
                              : (prof.patientId.trim().isNotEmpty
                                  ? prof.patientId.trim()
                                  : (prof.ciNumber.trim().isNotEmpty
                                      ? prof.ciNumber.trim()
                                      : (pid.length >= 8 ? 'CID #${pid.substring(0, 8).toUpperCase()}' : '')));
                          return Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                displayName,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0B1C30),
                                ),
                              ),
                              if (cid.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFD3E4FE),
                                    borderRadius: BorderRadius.circular(4),
                                  ),
                                  child: Text(
                                    cid,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFF494552),
                                    ),
                                  ),
                                ),
                            ],
                          );
                        },
                      ),
                      const SizedBox(height: 3),
                      ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) {
                          final prof = DemoPatientProfileStore.instance.currentProfile;
                          final guardianName = prof.fullName.trim().isNotEmpty
                              ? prof.fullName.trim()
                              : 'CareID Patient';
                          final isFamilyBooking =
                              _pet == null && _recipientType == 'FAMILY_MEMBER';
                          final dob = prof.dateOfBirth.trim();
                          final phone = prof.mobile.trim();
                          final parts = [
                            if (dob.isNotEmpty) dob,
                            if (phone.isNotEmpty) phone,
                          ];
                          final subtitle = isFamilyBooking
                              ? 'Booked / Managed by: $guardianName'
                              : (parts.isNotEmpty
                                  ? parts.join(' • ')
                                  : 'CareID Verified Patient Profile');
                          return Text(
                            subtitle,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF494552),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'CONSULTATION SCOPE',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF7A7583),
              letterSpacing: 0.5,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _consultationType.description.trim().isNotEmpty
                ? _consultationType.description.trim()
                : _consultationType.title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF0B1C30),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFF5AF8FB).withValues(alpha: 0.2),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.lock_outline, size: 16, color: Color(0xFF004F51)),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Medical records are shared only with your explicit consent',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF004F51),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Summary Card 4: Insurance & Estimated Copay
  Widget _buildInsurancePaymentCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 4,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  'CONSULTATION FEE & SUMMARY',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF494552),
                    letterSpacing: 0.6,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.credit_card, size: 16, color: Color(0xFF28006D)),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _consultationType.title,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    Text(
                      '${_consultationType.duration} • ${_consultationType.currency}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF7A7583),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    _consultationType.price.isNotEmpty
                        ? _consultationType.price
                        : '—',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF00696B),
                    ),
                  ),
                  Text(
                    'Consultation Fee',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Digital Appointment Pass Banner
  Widget _buildFastCheckInBanner() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF28006D),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 6,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 40,
            height: 40,
            decoration: const BoxDecoration(
              color: Color(0xFF3F1D8B),
              shape: BoxShape.circle,
            ),
            child: const Center(
              child: Icon(Icons.qr_code_scanner_rounded, size: 20, color: Color(0xFF56F5F8)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Digital Appointment Pass',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  'A verifiable CareID appointment pass will be linked to your booking once confirmed by the server.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFCFBDFF),
                    height: 1.4,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Policy & Cancellation Advisory Card
  Widget _buildPolicyCard() {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.check_circle_outline, size: 16, color: Color(0xFF28006D)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Cancellation and rescheduling eligibility follows the clinic policy returned with your confirmed booking.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showBookingErrorDialog(String message) async {
    if (!mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Booking Failed',
          style: GoogleFonts.plusJakartaSans(
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        content: Text(
          message,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'OK',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Persistent Bottom Actions (Confirm & Book Appointment + Back / Modify)
  Widget _buildBottomBar() {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FF).withValues(alpha: 0.95),
        border: Border(
          top: BorderSide(
            color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
            width: 1,
          ),
        ),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Primary Action: Confirm & Book Appointment
          GestureDetector(
            onTap: _isBooking
                ? null
                : () async {
                    final rawTime = _selectedSlot?.startTime ?? _timeSlot;
                    final timeSlot24 =
                        AppointmentsService.tryFormatTo24Hour(rawTime);
                    if (timeSlot24 == null) {
                      await _showBookingErrorDialog(
                        'Please select a valid appointment time slot before confirming.',
                      );
                      return;
                    }

                    setState(() => _isBooking = true);

                    try {
                      final dateStr =
                          '${_appointmentDate.year}-${_appointmentDate.month.toString().padLeft(2, '0')}-${_appointmentDate.day.toString().padLeft(2, '0')}';
                      final docId = _doctor.id;
                      final petId =
                          _pet != null ? _pet!['id']?.toString() : null;

                      final routeArgs = ModalRoute.of(context)?.settings.arguments;
                      final argsMap = routeArgs is Map<String, dynamic> ? routeArgs : const <String, dynamic>{};
                      final recipientType = _recipientType ??
                          argsMap['recipientType']?.toString() ??
                          AppointmentsRepository.instance.pendingRecipientType;
                      final familyMemberId = recipientType == 'FAMILY_MEMBER'
                          ? (_familyMemberId ??
                              argsMap['familyMemberId']?.toString() ??
                              AppointmentsRepository.instance.pendingFamilyMemberId)
                          : null;

                      if (!AppointmentsRepository.isTestMode) {
                        final res = await AppointmentsRepository.instance
                            .bookAppointmentAndFetch(
                          doctorProfileId: docId,
                          appointmentDate: dateStr,
                          startTime: timeSlot24,
                          durationMinutes: _consultationType.durationMinutes,
                          type: _consultationType.consultationType,
                          consultationServiceId:
                              _consultationType.id.isNotEmpty
                                  ? _consultationType.id
                                  : null,
                          slotId: _selectedSlot?.id,
                          scheduleId: _selectedSlot?.scheduleId,
                          facilityId: _consultationType.facilityId ??
                              _selectedSlot?.facilityId,
                          reason: _consultationType.title,
                          petId: petId,
                          recipientType: recipientType,
                          familyMemberId: familyMemberId,
                        );

                        if (!res.isSuccess || res.data == null) {
                          if (mounted) {
                            setState(() => _isBooking = false);
                            await _showBookingErrorDialog(
                              res.errorMessage ??
                                  'Unable to confirm booking with the CareID server. Please try again.',
                            );
                          }
                          return;
                        }

                        final hydratedApt = res.data!;
                        final petMap = _pet ?? hydratedApt.pet?.toLegacyPetMap();
                        if (mounted) {
                          setState(() => _isBooking = false);
                          Navigator.of(context).pushNamed(
                            AppRoutes.appointmentConfirmation,
                            arguments: {
                              'appointment': hydratedApt,
                              'pet': ?petMap,
                            },
                          );
                        }
                        return;
                      }

                      // Test mode synthetic booking
                      final profile =
                          DemoPatientProfileStore.instance.currentProfile;
                      final pName = profile.fullName.trim().isNotEmpty
                          ? profile.fullName
                          : 'CareID Patient';
                      final pid = SessionManager.instance.patientId.trim();
                      final cid = profile.patientId.trim().isNotEmpty
                          ? profile.patientId.trim()
                          : (profile.ciNumber.trim().isNotEmpty
                              ? profile.ciNumber.trim()
                              : (pid.length >= 8
                                  ? 'CID #${pid.substring(0, 8).toUpperCase()}'
                                  : ''));
                      final testAptId =
                          '#APT-${DateTime.now().millisecondsSinceEpoch.toString().substring(7)}';
                      final petSummary =
                          _pet != null ? PetSummary.fromMap(_pet!) : null;
                      final newApt = PatientAppointment(
                        id: testAptId,
                        appointmentNumber: testAptId,
                        rawStatus: 'SCHEDULED',
                        doctor: _doctor,
                        consultationType: _consultationType,
                        appointmentDate: _appointmentDate,
                        appointmentDateStr: dateStr,
                        startTimeStr: timeSlot24,
                        timeSlot: _timeSlot,
                        duration: _consultationType.duration,
                        durationMinutes: _consultationType.durationMinutes,
                        status: AppointmentStatus.upcoming,
                        patientName: pName,
                        careIdNumber: cid,
                        reasonForVisit: _consultationType.title,
                        copay: _consultationType.price,
                        insuranceName: '',
                        vaultRecordsSynced: 0,
                        qrPassRef: testAptId,
                        slotId: _selectedSlot?.id,
                        scheduleId: _selectedSlot?.scheduleId,
                        timezone: _timezone,
                        consultationServiceId: _consultationType.id,
                        facility: _doctor.facilityInfo,
                        pet: petSummary,
                        petId: petSummary?.id,
                      );
                      AppointmentsRepository.instance.addAppointment(newApt);
                      AppDataSyncManager.instance.notifyAppointmentsUpdated();

                      if (mounted) {
                        setState(() => _isBooking = false);
                        Navigator.of(context).pushNamed(
                          AppRoutes.appointmentConfirmation,
                          arguments: {
                            'appointment': newApt,
                            'pet': ?_pet,
                          },
                        );
                      }
                    } catch (e) {
                      if (mounted) {
                        setState(() => _isBooking = false);
                        final msg = e is ApiException
                            ? e.message
                            : 'Unable to confirm booking with the CareID server: $e';
                        await _showBookingErrorDialog(msg);
                      }
                    } finally {
                      if (mounted && _isBooking) {
                        setState(() => _isBooking = false);
                      }
                    }
                  },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 48,
              padding: const EdgeInsets.symmetric(horizontal: 12),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x3328006D),
                    blurRadius: 10,
                    offset: Offset(0, 4),
                  ),
                ],
              ),
              child: _isBooking
                  ? const Center(
                      child: SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(
                          color: Colors.white,
                          strokeWidth: 2,
                        ),
                      ),
                    )
                  : Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Flexible(
                          child: Text(
                            'Confirm & Book Appointment',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: Colors.white,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(Icons.arrow_forward_rounded, size: 16, color: Colors.white),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: 8),

          // Secondary Action: Back / Modify
          GestureDetector(
            onTap: () => Navigator.of(context).pop(),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 44,
              decoration: BoxDecoration(
                color: const Color(0xFFEFF4FF),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Center(
                child: Text(
                  'Back / Modify',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
