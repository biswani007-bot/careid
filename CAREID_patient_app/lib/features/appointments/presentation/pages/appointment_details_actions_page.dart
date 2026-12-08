import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../data/appointments_repository.dart';
import '../../data/appointments_service.dart';
import '../../data/calendar_service.dart';
import '../../domain/models/appointment_models.dart';
import '../widgets/cancel_appointment_dialog.dart';

/// Screen 9: Care ID - Appointment Details & Actions (`20:29860`)
class AppointmentDetailsActionsPage extends StatefulWidget {
  final PatientAppointment? appointment;

  const AppointmentDetailsActionsPage({super.key, this.appointment});

  @override
  State<AppointmentDetailsActionsPage> createState() =>
      _AppointmentDetailsActionsPageState();
}

class _AppointmentDetailsActionsPageState
    extends State<AppointmentDetailsActionsPage> {
  late PatientAppointment _appointment;
  AppointmentQrPass? _qrPass;
  bool _isLoadingQr = false;
  bool _didLoadQr = false;

  @override
  void initState() {
    super.initState();
    _appointment = widget.appointment ??
        AppointmentsRepository.instance.getAppointments()[0];
    _loadQrPass();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didLoadQr) return;
    _didLoadQr = true;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is PatientAppointment) {
      _appointment = args;
      _loadQrPass();
    }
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

  void _sharePass() {
    Share.share(
      'CareID Appointment Pass: ${_appointment.doctor.name} at ${_appointment.doctor.clinic} on ${DateFormat("EEE, MMM d, yyyy").format(_appointment.appointmentDate)} at ${_appointment.timeSlot}. Ref: ${_appointment.id}',
    );
  }

  void _addToCalendar() async {
    final success = await CalendarService.addAppointmentToCalendar(_appointment);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          success
              ? 'Opening calendar for ${DateFormat('EEE, MMM d').format(_appointment.appointmentDate)}...'
              : 'Could not launch calendar. Please check calendar permissions.',
        ),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  void _showCancelConfirmationDialog() {
    CancelAppointmentDialog.show(
      context,
      appointment: _appointment,
      onConfirmCancel: () async {
        final success = await AppointmentsRepository.instance.cancelAppointment(
          _appointment.id,
          reason: 'Cancelled by patient from app',
        );

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                success
                    ? 'Appointment ${_appointment.id} has been cancelled.'
                    : 'Cancellation failed. Please try again.',
                style: GoogleFonts.plusJakartaSans(fontSize: 13),
              ),
              backgroundColor: success ? const Color(0xFFBA1A1A) : Colors.red.shade900,
              behavior: SnackBarBehavior.floating,
            ),
          );
          if (success) {
            Navigator.of(context).pushReplacementNamed(AppRoutes.myAppointments);
          }
        }
      },
    );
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
                    // Top Auxiliary Action Sub-Bar
                    _buildSubBar(),
                    const SizedBox(height: 12),

                    // Section - Status & Countdown Hero Card
                    _buildHeroCountdownCard(),
                    const SizedBox(height: 16),

                    // Section - Doctor & Facility Card
                    _buildDoctorFacilityCard(),
                    const SizedBox(height: 16),

                    // Section - Fast Check-In Arrival Pass (QR Card)
                    _buildArrivalPassQrCard(),
                    const SizedBox(height: 16),

                    // Section - Action Panel (Management & Operations)
                    _buildActionPanel(),
                    const SizedBox(height: 16),

                    // Section - Cancellation & Policy Advisory Card
                    _buildPolicyAdvisoryCard(),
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

  /// Top Auxiliary Action Sub-Bar
  Widget _buildSubBar() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        GestureDetector(
          onTap: () {
            Navigator.of(context).pushReplacementNamed(AppRoutes.myAppointments);
          },
          behavior: HitTestBehavior.opaque,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.chevron_left, size: 20, color: Color(0xFF494552)),
              const SizedBox(width: 2),
              Text(
                'My Appointments',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
        Row(
          children: [
            GestureDetector(
              onTap: _sharePass,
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
            const SizedBox(width: 8),
            Container(
              width: 36,
              height: 36,
              decoration: const BoxDecoration(
                color: Color(0xFFE5EEFF),
                shape: BoxShape.circle,
              ),
              child: const Icon(Icons.more_vert, size: 16, color: Color(0xFF28006D)),
            ),
          ],
        ),
      ],
    );
  }

  /// Section - Status & Countdown Hero Card
  Widget _buildHeroCountdownCard() {
    final relDays = _formatRelativeDays(_appointment.appointmentDate);
    final formattedDate = DateFormat('EEEE, MMM d').format(_appointment.appointmentDate);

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
              Flexible(
                child: Container(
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
                      const SizedBox(width: 5),
                      Flexible(
                        child: Text(
                          _appointment.status == AppointmentStatus.cancelled
                              ? 'Cancelled'
                              : (_appointment.status == AppointmentStatus.completed
                                  ? 'Completed'
                                  : 'Confirmed • Upcoming'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF006E70),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'Ref: ',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    Text(
                      _appointment.id,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: const BoxDecoration(
                    color: Color(0xFF28006D),
                    shape: BoxShape.circle,
                  ),
                  child: const Center(
                    child: Icon(Icons.access_time_filled, size: 18, color: Colors.white),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        relDays,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF00696B),
                          letterSpacing: 0.6,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$formattedDate • ${_appointment.timeSlot}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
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

  /// Section - Doctor & Facility Card
  Widget _buildDoctorFacilityCard() {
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
          Row(
            children: [
              Container(
                width: 60,
                height: 60,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: Color(0xFFE5EEFF),
                ),
                child: ClipOval(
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
                    const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF28006D)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        clinicAddress,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: const Color(0xFF0B1C30),
                        ),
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

  /// Section - Fast Check-In Arrival Pass (QR Card)
  Widget _buildArrivalPassQrCard() {
    final qrData = _qrPass?.verificationUrl ??
        _qrPass?.token ??
        'CAREID:${_appointment.id}';

    return GestureDetector(
      onTap: () {
        Navigator.of(context).pushNamed(
          AppRoutes.kioskPass,
          arguments: _appointment,
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF3F1D8B), Color(0xFF28006D)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
          boxShadow: const [
            BoxShadow(
              color: Color(0x3328006D),
              blurRadius: 12,
              offset: Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.1),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.qr_code, size: 14, color: Colors.white),
                  const SizedBox(width: 6),
                  Text(
                    'Express Kiosk Pass',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),

            // Realistic QR Display
            Container(
              width: 140,
              height: 140,
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
              ),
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
            const SizedBox(height: 12),
            Text(
              'Tap to view full kiosk pass',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFAB8EFD),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              _appointment.isVeterinary
                  ? 'Pre-authorized for ${_appointment.pet?.name ?? "Pet"} (${_appointment.pet?.species ?? "Veterinary"})'
                  : 'Pre-authorized with verified Care ID records',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: Colors.white.withValues(alpha: 0.8),
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Section - Action Panel (Management & Operations)
  Widget _buildActionPanel() {
    return Column(
      children: [
        // Primary: Add to Calendar
        GestureDetector(
          onTap: _addToCalendar,
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: double.infinity,
            height: 48,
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
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                const Icon(Icons.event_available, size: 16, color: Colors.white),
                const SizedBox(width: 8),
                Text(
                  'Add to Calendar',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 10),

        // Dual Management Buttons: Reschedule + Cancel Visit
        Row(
          children: [
            Expanded(
              child: GestureDetector(
                onTap: () {
                  Navigator.of(context).pushNamed(
                    AppRoutes.rescheduleAppointment,
                    arguments: _appointment,
                  );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5EEFF),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.edit_calendar, size: 15, color: Color(0xFF28006D)),
                      const SizedBox(width: 6),
                      Text(
                        'Reschedule',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GestureDetector(
                onTap: _showCancelConfirmationDialog,
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDAD6),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.cancel_outlined, size: 15, color: Color(0xFF93000A)),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          'Cancel Visit',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF93000A),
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
    );
  }

  /// Section - Cancellation & Policy Advisory Card
  Widget _buildPolicyAdvisoryCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.info_outline, size: 18, color: Color(0xFF28006D)),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Flexible Policy',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Free cancellation or rescheduling up to 24 hours prior to appointment. Need help? Contact Mount Sinai reception.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: const Color(0xFF494552),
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
}
