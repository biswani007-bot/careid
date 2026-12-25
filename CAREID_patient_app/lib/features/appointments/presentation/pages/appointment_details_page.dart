import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../data/appointments_repository.dart';
import '../../data/appointments_service.dart';
import '../../data/calendar_service.dart';
import '../../domain/models/appointment_models.dart';
import '../widgets/patient_queue_status_card.dart';

/// Screen 8: Care ID - Appointment Details (`20:29399`)
class AppointmentDetailsPage extends StatefulWidget {
  final PatientAppointment? appointment;

  const AppointmentDetailsPage({super.key, this.appointment});

  @override
  State<AppointmentDetailsPage> createState() => _AppointmentDetailsPageState();
}

class _AppointmentDetailsPageState extends State<AppointmentDetailsPage>
    with WidgetsBindingObserver {
  late PatientAppointment _appointment;
  AppointmentQrPass? _qrPass;
  bool _isLoadingQr = false;
  bool _isRefreshingAppointment = false;
  String? _loadedArgsAppointmentId;

  bool get _isCancelled {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    return raw == 'CANCELLED' ||
        _appointment.status == AppointmentStatus.cancelled;
  }

  bool get _isNoShow {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    return raw == 'NO_SHOW';
  }

  bool get _isInactiveForActions => _isCancelled || _isNoShow;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _appointment = widget.appointment ??
        AppointmentsRepository.instance.getAppointments().first;
    _loadedArgsAppointmentId = _appointment.id;
    AppDataSyncManager.instance.appointmentsTick.addListener(
      _onAppointmentsTick,
    );
    _refreshAppointmentFromBackend();
    _loadQrPass();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is PatientAppointment && args.id != _loadedArgsAppointmentId) {
      _appointment = args;
      _loadedArgsAppointmentId = args.id;
      _refreshAppointmentFromBackend();
      _loadQrPass();
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && mounted) {
      _refreshAppointmentFromBackend();
    }
  }

  void _onAppointmentsTick() {
    if (!mounted || _appointment.id.isEmpty) return;
    final latest =
        AppointmentsRepository.instance.getAppointmentById(_appointment.id);
    if (latest != null &&
        (latest.rawStatus != _appointment.rawStatus ||
            latest.status != _appointment.status ||
            latest.cancellationReason != _appointment.cancellationReason)) {
      setState(() => _appointment = latest);
    }
  }

  Future<void> _refreshAppointmentFromBackend() async {
    if (_isRefreshingAppointment ||
        _appointment.id.isEmpty ||
        AppointmentsRepository.isTestMode) {
      return;
    }
    _isRefreshingAppointment = true;
    try {
      final res = await AppointmentsRepository.instance
          .fetchAppointmentById(_appointment.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _appointment = res.data!);
      }
    } catch (_) {
      // Keep last known authoritative state if offline
    } finally {
      _isRefreshingAppointment = false;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    AppDataSyncManager.instance.appointmentsTick.removeListener(
      _onAppointmentsTick,
    );
    super.dispose();
  }

  Future<void> _loadQrPass() async {
    if (_appointment.id.isEmpty) return;
    setState(() => _isLoadingQr = true);
    try {
      final res = await AppointmentsService.instance.getAppointmentQrPass(_appointment.id);
      if (mounted && res.isSuccess && res.data != null) {
        setState(() => _qrPass = res.data);
      }
    } catch (_) {
      // Best effort load
    } finally {
      if (mounted) setState(() => _isLoadingQr = false);
    }
  }

  String _formatRelativeDays(DateTime date) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final target = DateTime(date.year, date.month, date.day);
    final diff = target.difference(today).inDays;
    if (diff == 0) return 'TODAY';
    if (diff == 1) return 'TOMORROW';
    if (diff > 1) return 'IN $diff DAYS';
    return 'PAST';
  }

  Future<void> _launchDirections() async {
    final address = _appointment.doctor.clinic.isNotEmpty
        ? '${_appointment.doctor.clinic}, ${_appointment.doctor.address}'
        : _appointment.doctor.address;
    final encoded = Uri.encodeComponent(address.isNotEmpty ? address : 'Hospital');
    final geoUri = Uri.parse('geo:0,0?q=$encoded');
    try {
      if (await canLaunchUrl(geoUri)) {
        await launchUrl(geoUri, mode: LaunchMode.externalApplication);
      } else {
        final webUri = Uri.parse('https://www.google.com/maps/search/?api=1&query=$encoded');
        await launchUrl(webUri, mode: LaunchMode.externalApplication);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open map: $e')),
        );
      }
    }
  }

  Future<void> _launchCallClinic() async {
    const phone = '18005550199';
    final uri = Uri.parse('tel:$phone');
    try {
      if (await canLaunchUrl(uri)) {
        await launchUrl(uri);
      }
    } catch (_) {}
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
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Top Utility Context Bar
                    _buildTopContextBar(),
                    const SizedBox(height: 12),

                    // Countdown / Schedule Highlight Banner
                    _buildCountdownBanner(),
                    if (_appointment.id.isNotEmpty)
                      PatientQueueStatusCard(appointmentId: _appointment.id),
                    const SizedBox(height: 16),

                    // Doctor & Location Card
                    _buildDoctorLocationCard(),
                    const SizedBox(height: 16),

                    // Digital Arrival Pass / QR Card
                    _buildDigitalArrivalPassCard(),
                    const SizedBox(height: 16),

                    // Clinical Records & Vault Synced Card
                    _buildClinicalVaultCard(),
                    const SizedBox(height: 16),

                    // Consultation Parameters Card
                    _buildParametersCard(),
                    const SizedBox(height: 20),

                    // Primary Action Buttons Area
                    _buildActionButtonsArea(),
                    const SizedBox(height: 16),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 2),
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
          Expanded(
            child: Row(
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
                Flexible(
                  child: Text(
                    'Appointment Details',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 18,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox(),
                ),
              ],
            ),
          ),
          const CareIDNotificationButton(),
        ],
      ),
    );
  }

  /// Top Utility Context Bar
  Widget _buildTopContextBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: _statusBadgeBgColor(),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          color: _statusDotColor(),
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          _appointment.effectiveStatusLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _statusTextColor(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.verified, size: 14, color: Color(0xFF28006D)),
                  const SizedBox(width: 3),
                  Text(
                    'Verified',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            Share.share(
              'CareID Appointment Pass: ${_appointment.doctor.name} at ${_appointment.doctor.clinic} on ${DateFormat("EEE, MMM d, yyyy").format(_appointment.appointmentDate)} at ${_appointment.timeSlot}. Ref: ${_appointment.id}',
            );
          },
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 36,
            height: 36,
            decoration: const BoxDecoration(
              color: Color(0xFFE5EEFF),
              shape: BoxShape.circle,
            ),
            child: const Icon(Icons.share_outlined, size: 16, color: Color(0xFF28006D)),
          ),
        ),
      ],
    );
  }

  Color _statusBadgeBgColor() {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    if (raw == 'CANCELLED' || raw == 'NO_SHOW' || _appointment.status == AppointmentStatus.cancelled) {
      return const Color(0xFFFFDAD6);
    }
    if (raw == 'IN_PROGRESS') return const Color(0xFFEDE9FE);
    if (raw == 'COMPLETED' || _appointment.status == AppointmentStatus.completed) {
      return const Color(0xFFDCFCE7);
    }
    return const Color(0xFF56F5F8);
  }

  Color _statusDotColor() {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    if (raw == 'CANCELLED' || raw == 'NO_SHOW' || _appointment.status == AppointmentStatus.cancelled) {
      return const Color(0xFFB42318);
    }
    if (raw == 'IN_PROGRESS') return const Color(0xFF5B14B8);
    if (raw == 'COMPLETED' || _appointment.status == AppointmentStatus.completed) {
      return const Color(0xFF067647);
    }
    return const Color(0xFF00696B);
  }

  Color _statusTextColor() {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    if (raw == 'CANCELLED' || raw == 'NO_SHOW' || _appointment.status == AppointmentStatus.cancelled) {
      return const Color(0xFFB42318);
    }
    if (raw == 'IN_PROGRESS') return const Color(0xFF5B14B8);
    if (raw == 'COMPLETED' || _appointment.status == AppointmentStatus.completed) {
      return const Color(0xFF067647);
    }
    return const Color(0xFF006E70);
  }

  /// Countdown / Schedule Highlight Banner
  Widget _buildCountdownBanner() {
    final raw = (_appointment.rawStatus ?? '').trim().toUpperCase();
    final formattedDate = DateFormat('EEEE, MMM d').format(_appointment.appointmentDate);

    String eyebrow;
    String subtitle;
    if (raw == 'IN_PROGRESS') {
      eyebrow = 'IN PROGRESS';
      subtitle = '${_appointment.timeSlot} • Session In Progress';
    } else if (raw == 'COMPLETED' || _appointment.status == AppointmentStatus.completed) {
      eyebrow = 'COMPLETED';
      subtitle = '${_appointment.timeSlot} • Visit Completed';
    } else if (raw == 'CANCELLED' || _appointment.status == AppointmentStatus.cancelled) {
      eyebrow = 'CANCELLED';
      subtitle = '${_appointment.timeSlot} • Appointment Cancelled';
    } else if (raw == 'NO_SHOW') {
      eyebrow = 'NO SHOW';
      subtitle = _appointment.timeSlot;
    } else if (raw == 'RESCHEDULED') {
      eyebrow = 'RESCHEDULED • ${_formatRelativeDays(_appointment.appointmentDate)}';
      subtitle = '${_appointment.timeSlot} • Updated Schedule';
    } else {
      eyebrow = _formatRelativeDays(_appointment.appointmentDate);
      subtitle = _appointment.timeSlot;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFF28006D),
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2628006D),
            blurRadius: 10,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.15),
              borderRadius: BorderRadius.circular(10),
            ),
            child: const Center(
              child: Icon(Icons.calendar_today_rounded, size: 22, color: Colors.white),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.access_time_filled, size: 14, color: Color(0xFF5AF8FB)),
                    const SizedBox(width: 4),
                    Text(
                      eyebrow,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF5AF8FB),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  formattedDate,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFFCFBDFF),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Doctor & Location Card
  Widget _buildDoctorLocationCard() {
    final clinicName = _appointment.doctor.clinic.isNotEmpty
        ? _appointment.doctor.clinic
        : 'CareID Health Center';
    final clinicAddress = _appointment.doctor.address.isNotEmpty
        ? _appointment.doctor.address
        : 'Address on file';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Doctor Info
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: const Color(0xFFE5EEFF),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(12),
                  child: Image.asset(
                    _appointment.doctor.avatarAsset,
                    width: 60,
                    height: 60,
                    fit: BoxFit.cover,
                    errorBuilder: (_, __, ___) => const Icon(
                      Icons.person,
                      size: 32,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      _appointment.doctor.name,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _appointment.doctor.specialty,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      clinicName,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // Facility Location Details
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.location_on_outlined, size: 18, color: Color(0xFF28006D)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            clinicName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          Text(
                            clinicAddress,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: GestureDetector(
                        onTap: _launchDirections,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD3E4FE),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.directions_outlined,
                                  size: 14, color: Color(0xFF28006D)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Directions',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF28006D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: GestureDetector(
                        onTap: _launchCallClinic,
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          height: 36,
                          decoration: BoxDecoration(
                            color: const Color(0xFFD3E4FE),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              const Icon(Icons.call_outlined,
                                  size: 14, color: Color(0xFF28006D)),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  'Call Clinic',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF28006D),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Digital Arrival Pass / QR Card
  Widget _buildDigitalArrivalPassCard() {
    final qrData = _qrPass?.verificationUrl ??
        _qrPass?.token ??
        'CAREID:${_appointment.id}';

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.qr_code_2, size: 20, color: Color(0xFF28006D)),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Digital Arrival Pass',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFE5EEFF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  'Kiosk Ready',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF494552),
                  ),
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
                // QR Box with Tap to Enlarge
                GestureDetector(
                  onTap: () {
                    Navigator.of(context).pushNamed(
                      AppRoutes.kioskPass,
                      arguments: _appointment,
                    );
                  },
                  child: Container(
                    width: 86,
                    padding: const EdgeInsets.all(6),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 2,
                          offset: Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Column(
                      children: [
                        SizedBox(
                          width: 70,
                          height: 70,
                          child: QrImageView(
                            data: qrData,
                            version: QrVersions.auto,
                            eyeStyle: const QrEyeStyle(
                              eyeShape: QrEyeShape.square,
                              color: Color(0xFF28006D),
                            ),
                            dataModuleStyle: const QrDataModuleStyle(
                              dataModuleShape: QrDataModuleShape.square,
                              color: Color(0xFF28006D),
                            ),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Tap to Enlarge',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Secure Kiosk Pass',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        'Scan at ${_appointment.doctor.clinic.isNotEmpty ? _appointment.doctor.clinic : "clinic"} terminal upon arrival for instantaneous queue clearance.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 11,
                          color: const Color(0xFF494552),
                          height: 1.35,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        children: [
                          const Icon(Icons.flash_on, size: 14, color: Color(0xFF00696B)),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              'Pass: ${_qrPass?.passId ?? _appointment.qrPassRef}',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF00696B),
                              ),
                            ),
                          ),
                        ],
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

  /// Clinical Records & Vault Synced Card / Pet Info Card
  Widget _buildClinicalVaultCard() {
    final isVet = _appointment.isVeterinary || _appointment.pet != null;

    if (isVet) {
      final pet = _appointment.pet;
      return Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 4,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Expanded(
                  child: Text(
                    'VETERINARY PATIENT PROFILE',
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
                const SizedBox(width: 6),
                const Icon(Icons.pets, size: 16, color: Color(0xFF00696B)),
              ],
            ),
            const SizedBox(height: 12),
            _buildVaultDocItem(
              title: '${pet?.name ?? "Pet"} (${pet?.species ?? "Veterinary Patient"})',
              subtitle: 'Breed: ${pet?.breed?.isNotEmpty == true ? pet!.breed : "Registered"} • Microchip: ${pet?.microchipId ?? "Verified"}',
              icon: Icons.pets,
            ),
            const SizedBox(height: 8),
            _buildVaultDocItem(
              title: 'Pet Health Records',
              subtitle: 'Vaccinations and clinical dossier linked to CareID',
              icon: Icons.verified_user_outlined,
            ),
            const SizedBox(height: 12),
            Text(
              'Pet Consultation Checklist',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 6),
            _buildChecklistItem('Ensure pet is leashed or in a secure carrier'),
            const SizedBox(height: 4),
            _buildChecklistItem('Bring previous medical history or medication containers'),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'CLINICAL CONTEXT SYNCED',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF494552),
                  letterSpacing: 0.6,
                ),
              ),
              const Icon(Icons.shield_outlined, size: 16, color: Color(0xFF00696B)),
            ],
          ),
          const SizedBox(height: 12),
          _buildVaultDocItem(
            title: 'Medical Health Profile',
            subtitle: 'Synced from CareID',
            icon: Icons.assignment_outlined,
          ),
          const SizedBox(height: 12),
          Text(
            'Patient Checklist',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 6),
          _buildChecklistItem('Bring current physical prescription list if applicable'),
          const SizedBox(height: 4),
          _buildChecklistItem('Arrive 10 minutes prior for digital kiosk check-in'),
        ],
      ),
    );
  }

  Widget _buildVaultDocItem({
    required String title,
    required String subtitle,
    required IconData icon,
  }) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFF56F5F8),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Center(
              child: Icon(icon, size: 18, color: const Color(0xFF004F51)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                Text(
                  subtitle,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
          const Icon(Icons.check_circle, size: 16, color: Color(0xFF00696B)),
        ],
      ),
    );
  }

  Widget _buildChecklistItem(String text) {
    return Row(
      children: [
        const Icon(Icons.check_circle_outline, size: 14, color: Color(0xFF00696B)),
        const SizedBox(width: 6),
        Expanded(
          child: Text(
            text,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
      ],
    );
  }

  /// Consultation Parameters Card
  Widget _buildParametersCard() {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 4,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'VISIT PARAMETERS',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF494552),
              letterSpacing: 0.6,
            ),
          ),
          const SizedBox(height: 12),
          _buildParamRow('Visit Type', _appointment.consultationType.title),
          const SizedBox(height: 8),
          _buildParamRow('Reason', _appointment.reasonForVisit),
          const SizedBox(height: 8),
          _buildParamRow('Insurance', _appointment.insuranceName),
          const SizedBox(height: 8),
          _buildParamRow('Copay Status', '${_appointment.copay} (Pre-authorized)'),
        ],
      ),
    );
  }

  Widget _buildParamRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 100,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF7A7583),
            ),
          ),
        ),
        Expanded(
          child: Text(
            value,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
      ],
    );
  }

  /// Primary Action Buttons Area
  Widget _buildActionButtonsArea() {
    final isDisabled = _isInactiveForActions;
    return Column(
      children: [
        // Primary CTA: Chat with The Facility
        Semantics(
          button: true,
          enabled: !isDisabled,
          label: 'Chat with The Facility',
          child: GestureDetector(
            key: const Key('appointment_chat_facility_button'),
            onTap: isDisabled
                ? null
                : () {
                    Navigator.of(context).pushNamed(AppRoutes.liveChat);
                  },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 48,
              decoration: BoxDecoration(
                color: isDisabled ? const Color(0xFFE4E7EC) : null,
                gradient: isDisabled
                    ? null
                    : const LinearGradient(
                        colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                      ),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: isDisabled
                    ? const []
                    : const [
                        BoxShadow(
                          color: Color(0x3328006D),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    Icons.chat_bubble_outline,
                    size: 16,
                    color: isDisabled ? const Color(0xFF98A2B3) : Colors.white,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Chat with The Facility',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color:
                            isDisabled ? const Color(0xFF98A2B3) : Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),

        // Secondary: Manage Appointment & Actions
        Semantics(
          button: true,
          enabled: !isDisabled,
          label: 'Manage Appointment & Actions',
          child: GestureDetector(
            key: const Key('appointment_manage_actions_button'),
            onTap: isDisabled
                ? null
                : () {
                    Navigator.of(context)
                        .pushNamed(
                          AppRoutes.appointmentDetailsActions,
                          arguments: _appointment,
                        )
                        .then((_) => _refreshAppointmentFromBackend());
                  },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 46,
              decoration: BoxDecoration(
                color: isDisabled
                    ? const Color(0xFFF2F4F7)
                    : const Color(0xFFE5EEFF),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Flexible(
                    child: Text(
                      'Manage Appointment & Actions',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: isDisabled
                            ? const Color(0xFF98A2B3)
                            : const Color(0xFF28006D),
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: isDisabled
                        ? const Color(0xFF98A2B3)
                        : const Color(0xFF28006D),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
