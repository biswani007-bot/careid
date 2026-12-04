import 'dart:io';
import 'package:careid_doctor/core/constants/api_constants.dart';
import 'package:careid_doctor/core/routes/app_routes.dart';
import 'package:careid_doctor/core/services/session_service.dart';
import 'package:careid_doctor/core/widgets/doctor_avatar_widget.dart';
import 'package:careid_doctor/core/widgets/patient_avatar_helper.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'e2e_method_channel_spy.dart';

class ContractBackendRouter {
  final List<Map<String, dynamic>> appointments;
  final Map<String, Map<String, dynamic>> referralsById;
  final Map<String, List<Map<String, dynamic>>> availableSlotsByDate;
  int? injectDetailsStatusCode;
  bool injectDetailsSocketError = false;
  int? injectCancelStatusCode;
  bool injectCancelSocketError = false;
  int? injectRescheduleStatusCode;
  int? injectOverviewStatusCode;
  int? injectRecordStatusCode;
  int? injectPatientStatusCode;
  int cancelCallCount = 0;
  int rescheduleCallCount = 0;
  final List<String> fetchedEndpoints = [];
  Map<String, dynamic>? lastCancelPayload;
  Map<String, dynamic>? lastReschedulePayload;

  ContractBackendRouter({
    required List<Map<String, dynamic>> initialAppointments,
    Map<String, Map<String, dynamic>>? referralsById,
    Map<String, List<Map<String, dynamic>>>? availableSlotsByDate,
  })  : appointments = initialAppointments.map((e) => Map<String, dynamic>.from(e)).toList(),
        referralsById = referralsById ?? {},
        availableSlotsByDate = availableSlotsByDate ?? {};

  Future<List<Map<String, dynamic>>> fetchAppointments() async {
    fetchedEndpoints.add('GET /appointments/my/doctor');
    if (injectOverviewStatusCode != null) {
      throw HttpException('HTTP ${injectOverviewStatusCode!}');
    }
    return appointments;
  }

  Future<Map<String, dynamic>> fetchAppointmentById(String id) async {
    fetchedEndpoints.add('GET /appointments/$id');
    if (injectDetailsSocketError) {
      throw const SocketException('Network unreachable');
    }
    if (injectDetailsStatusCode != null) {
      throw HttpException('HTTP ${injectDetailsStatusCode!}');
    }
    return appointments.firstWhere(
      (a) => a['id'] == id,
      orElse: () => throw const HttpException('HTTP 404'),
    );
  }

  Future<Map<String, dynamic>> cancelAppointment(
    String id,
    Map<String, dynamic> payload,
  ) async {
    cancelCallCount++;
    lastCancelPayload = Map<String, dynamic>.from(payload);
    if (injectCancelSocketError) {
      throw const SocketException('Timeout');
    }
    if (injectCancelStatusCode != null) {
      throw HttpException('HTTP ${injectCancelStatusCode!}');
    }
    final idx = appointments.indexWhere((a) => a['id'] == id);
    if (idx == -1) throw const HttpException('HTTP 404');
    final appt = Map<String, dynamic>.from(appointments[idx]);
    if (appt['status'] == 'CANCELLED') {
      throw const HttpException('HTTP 409');
    }
    final cancelledAt = DateTime.now().toUtc().toIso8601String();
    appt['status'] = 'CANCELLED';
    appt['cancellationReason'] = payload['cancellationReason'];
    appt['cancelledAt'] = cancelledAt;
    appointments[idx] = appt;

    final bool returnRefRequested = payload['returnReferral'] == true;
    final ref = appt['referral'] as Map<String, dynamic>?;
    final bool canReturnRef =
        returnRefRequested &&
        appt['bookingSource'] == 'REFERRAL' &&
        ref != null &&
        ref['referringDoctor'] != null;

    return {
      'appointment': appt,
      'dispatchStatus': {
        'appointmentCancelled': true,
        'slotReleased': true,
        'patientNotified': true,
        'referralReturned': canReturnRef,
        'notificationsSent': ['patient-in-app'],
      },
    };
  }

  Future<Map<String, dynamic>> rescheduleAppointment(
    String id,
    Map<String, dynamic> payload,
  ) async {
    rescheduleCallCount++;
    lastReschedulePayload = Map<String, dynamic>.from(payload);
    if (injectRescheduleStatusCode != null) {
      throw HttpException('HTTP ${injectRescheduleStatusCode!}');
    }
    final idx = appointments.indexWhere((a) => a['id'] == id);
    if (idx == -1) throw const HttpException('HTTP 404');
    final appt = Map<String, dynamic>.from(appointments[idx]);
    appt['appointmentDate'] = payload['appointmentDate'];
    appt['startTime'] = payload['startTime'];
    appt['endTime'] = payload['endTime'];
    if (payload['startAtUtc'] != null) appt['startAtUtc'] = payload['startAtUtc'];
    if (payload['endAtUtc'] != null) appt['endAtUtc'] = payload['endAtUtc'];
    appt['status'] = 'RESCHEDULED';
    appointments[idx] = appt;
    return appt;
  }

  Future<Map<String, dynamic>> fetchReferralById(String? referralId) async {
    if (referralId == null || referralId.isEmpty) {
      throw const HttpException('Missing referralId');
    }
    fetchedEndpoints.add('GET /referrals/$referralId');
    final ref = referralsById[referralId];
    if (ref == null) {
      throw const HttpException('HTTP 404');
    }
    return ref;
  }

  Future<Map<String, dynamic>> fetchRecordById(String recordId) async {
    fetchedEndpoints.add('GET /medical-records/$recordId');
    if (injectRecordStatusCode != null) {
      throw HttpException('HTTP ${injectRecordStatusCode!}');
    }
    return {'id': recordId, 'title': 'Authorized Record'};
  }

  Future<Map<String, dynamic>> fetchPatientById(String patientId) async {
    fetchedEndpoints.add('GET /doctors/patients/$patientId');
    if (injectPatientStatusCode != null) {
      throw HttpException('HTTP ${injectPatientStatusCode!}');
    }
    for (final a in appointments) {
      final p = a['patient'] as Map<String, dynamic>?;
      if (p != null && p['id'] == patientId) {
        return {
          ...p,
          'clinicalAlerts': a['clinicalAlerts'] ?? [],
        };
      }
    }
    throw const HttpException('HTTP 404');
  }
}

class ContractDoctorAppShell extends StatelessWidget {
  final ContractBackendRouter router;
  final String initialRoute;
  final Object? initialArguments;

  const ContractDoctorAppShell({
    super.key,
    required this.router,
    this.initialRoute = AppRoutes.appointmentsOverview,
    this.initialArguments,
  });

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      initialRoute: initialRoute,
      onGenerateRoute: (settings) {
        final args = settings.arguments ??
            (settings.name == initialRoute ? initialArguments : null);
        switch (settings.name) {
          case AppRoutes.dashboard:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractDashboardScreen(router: router),
            );
          case AppRoutes.appointmentsOverview:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractOverviewScreen(router: router),
            );
          case AppRoutes.appointmentDetails:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractDetailsScreen(
                router: router,
                appointmentId: _extractId(args),
              ),
            );
          case AppRoutes.cancelAppointment:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractCancelScreen(
                router: router,
                appointment: args as Map<String, dynamic>?,
              ),
            );
          case AppRoutes.cancellationConfirmation:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractCancelConfirmationScreen(
                router: router,
                args: (args as Map<String, dynamic>?) ?? const {},
              ),
            );
          case AppRoutes.appointmentCancelled:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractCancelledScreen(
                args: (args as Map<String, dynamic>?) ?? const {},
              ),
            );
          case AppRoutes.rescheduleAppointment:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractRescheduleScreen(
                router: router,
                appointment: args as Map<String, dynamic>?,
              ),
            );
          case AppRoutes.selectNewSlot:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractSelectSlotScreen(
                router: router,
                args: (args as Map<String, dynamic>?) ?? const {},
              ),
            );
          case AppRoutes.reviewReschedule:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractReviewRescheduleScreen(
                router: router,
                args: (args as Map<String, dynamic>?) ?? const {},
              ),
            );
          case AppRoutes.rescheduleSuccess:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractRescheduleSuccessScreen(
                args: (args as Map<String, dynamic>?) ?? const {},
              ),
            );
          case AppRoutes.referralDetails:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractReferralDetailsScreen(
                router: router,
                referralId: args is String
                    ? args
                    : (args is Map ? args['id']?.toString() : null),
              ),
            );
          case AppRoutes.patientSummary:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractPatientScreen(
                router: router,
                patientId: args is String
                    ? args
                    : (args is Map ? args['id']?.toString() : null),
                isProfile: false,
              ),
            );
          case AppRoutes.patientProfile:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractPatientScreen(
                router: router,
                patientId: args is String
                    ? args
                    : (args is Map ? args['id']?.toString() : null),
                isProfile: true,
              ),
            );
          case AppRoutes.medicalRecordDetails:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractMedicalRecordScreen(
                router: router,
                recordId: args is String ? args : (args is Map ? args['id']?.toString() ?? '' : ''),
              ),
            );
          default:
            return MaterialPageRoute(
              settings: settings,
              builder: (_) => _ContractOverviewScreen(router: router),
            );
        }
      },
    );
  }

  static String? _extractId(Object? args) {
    if (args is String) return args;
    if (args is Map) return args['id']?.toString();
    return null;
  }
}

class _ContractDashboardScreen extends StatefulWidget {
  final ContractBackendRouter router;
  const _ContractDashboardScreen({required this.router});

  @override
  State<_ContractDashboardScreen> createState() => _ContractDashboardScreenState();
}

class _ContractDashboardScreenState extends State<_ContractDashboardScreen> {
  List<Map<String, dynamic>>? _appointments;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await widget.router.fetchAppointments();
      if (mounted) setState(() => _appointments = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Doctor Dashboard')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Error loading dashboard: $_error'),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final list = _appointments ?? [];
    final activeToday = list
        .where((a) => a['status'] != 'CANCELLED' && a['status'] != 'NO_SHOW')
        .toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('Doctor Dashboard'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text('Today Patients: ${activeToday.length}', key: const Key('today_patients_count')),
          const SizedBox(height: 8),
          ElevatedButton(
            onPressed: () async {
              await Navigator.pushNamed(context, AppRoutes.appointmentsOverview);
              await _load();
            },
            child: const Text('View Schedule'),
          ),
          const SizedBox(height: 16),
          const Text('Recently Viewed'),
          for (final a in activeToday)
            Builder(
              builder: (context) {
                final pat = (a['patient'] as Map<String, dynamic>?) ?? {};
                final name = pat['fullName']?.toString() ?? 'Unknown Patient';
                return ListTile(
                  leading: PatientAvatarHelper.buildAvatar(
                    name: name,
                    photoUrl: pat['photoUrl']?.toString(),
                  ),
                  title: Text(name),
                  subtitle: Text(a['reasonForVisit']?.toString() ?? 'No reason for visit provided'),
                );
              },
            ),
        ],
      ),
    );
  }
}

class _ContractOverviewScreen extends StatefulWidget {
  final ContractBackendRouter router;
  const _ContractOverviewScreen({required this.router});

  @override
  State<_ContractOverviewScreen> createState() => _ContractOverviewScreenState();
}

class _ContractOverviewScreenState extends State<_ContractOverviewScreen> {
  List<Map<String, dynamic>>? _appointments;
  String? _error;
  int _tabIndex = 0; // 0: Upcoming, 1: Completed, 2: Cancelled

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    try {
      final list = await widget.router.fetchAppointments();
      if (mounted) setState(() => _appointments = list);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Clinical Appointments')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Failed to load appointments: $_error'),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }

    final all = _appointments ?? [];
    final upcoming = all
        .where((a) => !['COMPLETED', 'CANCELLED', 'NO_SHOW'].contains(a['status']))
        .toList();
    final completed = all.where((a) => a['status'] == 'COMPLETED').toList();
    final cancelled = all
        .where((a) => a['status'] == 'CANCELLED' || a['status'] == 'NO_SHOW')
        .toList();

    final visible = _tabIndex == 0 ? upcoming : (_tabIndex == 1 ? completed : cancelled);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Clinical Appointments'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Column(
        children: [
          Row(
            children: [
              TextButton(
                onPressed: () => setState(() => _tabIndex = 0),
                child: Text('Upcoming (${upcoming.length})'),
              ),
              TextButton(
                onPressed: () => setState(() => _tabIndex = 1),
                child: Text('Completed (${completed.length})'),
              ),
              TextButton(
                onPressed: () => setState(() => _tabIndex = 2),
                child: Text('Cancelled (${cancelled.length})'),
              ),
            ],
          ),
          Expanded(
            child: ListView.builder(
              itemCount: visible.length,
              itemBuilder: (context, idx) {
                final a = visible[idx];
                final pat = (a['patient'] as Map<String, dynamic>?) ?? {};
                final patName = pat['fullName']?.toString() ?? 'Unknown Patient';
                final startUtc = a['startAtUtc']?.toString();
                final endUtc = a['endAtUtc']?.toString();
                final dur = a['durationMinutes'];
                final fac = a['facility'] as Map<String, dynamic>?;
                final isVirtual = a['isVirtual'] == true;
                final locLabel = isVirtual
                    ? 'Virtual Consultation'
                    : (fac?['name']?.toString() ?? 'Facility unavailable');
                final reason = (a['reasonForVisit']?.toString().trim().isNotEmpty ?? false)
                    ? a['reasonForVisit'].toString()
                    : ((a['notes']?.toString().trim().isNotEmpty ?? false)
                        ? a['notes'].toString()
                        : 'No reason for visit provided');
                final isTerminal = ['COMPLETED', 'CANCELLED', 'NO_SHOW'].contains(a['status']);

                return Card(
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            PatientAvatarHelper.buildAvatar(
                              name: patName,
                              photoUrl: pat['photoUrl']?.toString(),
                            ),
                            const SizedBox(width: 8),
                            Expanded(child: Text(patName)),
                            Text(a['appointmentNumber']?.toString() ?? ''),
                          ],
                        ),
                        if (startUtc != null)
                          Text(_formatDateTimeSummary(startUtc, endUtc, dur)),
                        Text(locLabel),
                        Text(reason),
                        Row(
                          children: [
                            TextButton(
                              onPressed: () async {
                                await Navigator.pushNamed(
                                  context,
                                  AppRoutes.appointmentDetails,
                                  arguments: a['id'],
                                );
                                await _load();
                              },
                              child: const Text('View Details'),
                            ),
                            if (!isTerminal)
                              TextButton(
                                onPressed: () async {
                                  await Navigator.pushNamed(
                                    context,
                                    AppRoutes.rescheduleAppointment,
                                    arguments: a,
                                  );
                                  await _load();
                                },
                                child: const Text('Reschedule'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

String _formatDateTimeSummary(String startUtc, String? endUtc, dynamic durationMinutes) {
  final start = DateTime.parse(startUtc).toLocal();
  final dateStr = DateFormat('EEE, MMM d, yyyy').format(start);
  final startStr = DateFormat('hh:mm a').format(start);
  final endStr = endUtc != null && endUtc.isNotEmpty
      ? DateFormat('hh:mm a').format(DateTime.parse(endUtc).toLocal())
      : null;
  final durStr = durationMinutes != null ? '$durationMinutes Mins' : 'Duration unavailable';
  return endStr != null
      ? '$dateStr • $startStr – $endStr ($durStr)'
      : '$dateStr • $startStr ($durStr)';
}

class _ContractDetailsScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final String? appointmentId;

  const _ContractDetailsScreen({required this.router, required this.appointmentId});

  @override
  State<_ContractDetailsScreen> createState() => _ContractDetailsScreenState();
}

class _ContractDetailsScreenState extends State<_ContractDetailsScreen> {
  Map<String, dynamic>? _appt;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _error = null);
    if (widget.appointmentId == null || widget.appointmentId!.isEmpty) {
      setState(() => _error = 'Missing appointment ID');
      return;
    }
    try {
      final data = await widget.router.fetchAppointmentById(widget.appointmentId!);
      if (mounted) setState(() => _appt = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Appointment Details')),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Error loading appointment: $_error'),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final appt = _appt;
    if (appt == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final pat = (appt['patient'] as Map<String, dynamic>?) ?? {};
    final patName = pat['fullName']?.toString() ?? 'Unknown Patient';
    final patId = pat['id']?.toString() ?? '';
    final ec = pat['emergencyContact'] as Map<String, dynamic>?;
    final ins = pat['insuranceSummary'] as Map<String, dynamic>?;
    final bookingSource = appt['bookingSource']?.toString() ?? 'LEGACY_UNKNOWN';
    final referral = appt['referral'] as Map<String, dynamic>?;
    final refDoc = referral?['referringDoctor'] as Map<String, dynamic>?;
    final refAttachments = (referral?['attachments'] as List?) ?? [];
    final alerts = (appt['clinicalAlerts'] as List?) ?? [];
    final vault = (appt['preAuthorizedVaultRecords'] as Map<String, dynamic>?) ?? {};
    final vaultRecords = (vault['records'] as List?) ?? [];
    final sharedCount = vault['sharedCount'] ?? 0;
    final fac = appt['facility'] as Map<String, dynamic>?;
    final room = appt['facilityRoom'] as Map<String, dynamic>?;
    final isVirtual = appt['isVirtual'] == true;
    final startUtc = appt['startAtUtc']?.toString();
    final endUtc = appt['endAtUtc']?.toString();
    final dur = appt['durationMinutes'];
    final reasonRaw = appt['reasonForVisit']?.toString().trim() ?? '';
    final notesRaw = appt['notes']?.toString().trim() ?? '';
    final chiefComplaint = reasonRaw.isNotEmpty
        ? reasonRaw
        : (notesRaw.isNotEmpty ? notesRaw : 'No reason for visit provided');
    final isTerminal = ['COMPLETED', 'CANCELLED', 'NO_SHOW'].contains(appt['status']);

    String? dynamicRelative;
    if (startUtc != null) {
      final diff = DateTime.parse(startUtc).toUtc().difference(DateTime.now().toUtc());
      if (diff.inMinutes > 0 && diff.inHours < 24) {
        dynamicRelative = 'In ${diff.inHours > 0 ? '${diff.inHours}h' : '${diff.inMinutes}m'}';
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Appointment Details'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(appt['appointmentNumber']?.toString() ?? ''),
            Text(appt['status']?.toString() ?? ''),
            if (dynamicRelative != null) Text(dynamicRelative),
            if (startUtc != null) Text(_formatDateTimeSummary(startUtc, endUtc, dur)),
            if (dur == null) const Text('Duration unavailable'),
            const Divider(),

            // Booking Source & Referral Card
            if (bookingSource == 'DIRECT') ...[
              const Text('Direct Booking'),
            ] else if (bookingSource == 'LEGACY_UNKNOWN') ...[
              const Text('Booking source unavailable'),
            ] else if (bookingSource == 'REFERRAL') ...[
              const Text('Referred Patient'),
              if (referral == null)
                const Text('Referral details unavailable')
              else ...[
                Text(referral['referralNumber']?.toString() ?? ''),
                Text(referral['createdAt']?.toString() ?? ''),
                if (refDoc == null)
                  const Text('Referring clinician unavailable')
                else
                  Text(
                    refDoc['primarySpecialization'] != null
                        ? '${refDoc['fullName']} (${refDoc['primarySpecialization']})'
                        : '${refDoc['fullName']}',
                  ),
                if (refAttachments.isEmpty)
                  const Text('No referral documents attached')
                else
                  for (final att in refAttachments) Text(att['fileName'].toString()),
                TextButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.referralDetails,
                    arguments: referral['id'],
                  ),
                  child: const Text('View Inbound Referral Packet'),
                ),
              ],
            ],
            const Divider(),

            // Patient Summary
            Row(
              children: [
                PatientAvatarHelper.buildAvatar(
                  name: patName,
                  photoUrl: pat['photoUrl']?.toString(),
                ),
                const SizedBox(width: 8),
                Text(patName),
              ],
            ),
            Text(PatientAvatarHelper.formatBloodGroup(pat['bloodGroup']?.toString())),
            Text(pat['mrn']?.toString() ?? ''),
            if (ins != null && ins['hasActiveInsurance'] == true)
              Text('${ins['providerName']} • ${ins['policyNumberMasked'] ?? ''}')
            else
              const Text('No active insurance on file'),
            if (ec == null)
              const Text('No emergency contact on file')
            else ...[
              Text('${ec['name']}${ec['relationship'] != null ? ' (${ec['relationship']})' : ''}'),
              ElevatedButton(
                onPressed: (ec['phone']?.toString().trim().isNotEmpty ?? false)
                    ? () {
                        const MethodChannel(E2eMethodChannelSpy.dialerChannel).invokeMethod(
                          'dial',
                          {'uri': 'tel:${ec['phone']}'},
                        );
                      }
                    : null,
                child: const Text('Call Emergency Contact'),
              ),
            ],
            const Divider(),

            // Critical Clinical Alerts
            const Text('Critical Clinical Alerts'),
            if (alerts.isEmpty)
              const Text('No recorded critical clinical alerts')
            else
              for (final al in alerts)
                Text('${al['label']} • ${al['severity']} • ${al['source']}'),
            const Divider(),

            // Facility & Logistics
            if (isVirtual)
              const Text('Virtual Consultation')
            else if (fac == null) ...[
              const Text('Not assigned'),
              const Text('Address unavailable'),
              const Text('Room not assigned'),
            ] else ...[
              Text(fac['name'].toString()),
              Text(
                (fac['streetAddress']?.toString().isNotEmpty ?? false)
                    ? '${fac['streetAddress']}, ${fac['city'] ?? ''}'
                    : 'Address unavailable',
              ),
              Text(room != null ? room['roomNumber'].toString() : 'Room not assigned'),
            ],
            const Divider(),

            // Chief Complaint
            Text(chiefComplaint),
            const Divider(),

            // Pre-authorized Vault Records
            Text('$sharedCount Shared'),
            if (vaultRecords.isEmpty)
              const Text('No records shared for this appointment')
            else
              for (final r in vaultRecords)
                ListTile(
                  title: Text(r['title'].toString()),
                  onTap: () => Navigator.pushNamed(
                    context,
                    AppRoutes.medicalRecordDetails,
                    arguments: r['id'],
                  ),
                ),
            const Divider(),

            // Clinical Actions
            ElevatedButton(
              onPressed: isTerminal
                  ? null
                  : () => Navigator.pushNamed(
                        context,
                        AppRoutes.patientProfile,
                        arguments: patId,
                      ),
              child: const Text('Start Clinical Visit'),
            ),
            ElevatedButton(
              onPressed: () => Navigator.pushNamed(
                context,
                AppRoutes.patientProfile,
                arguments: patId,
              ),
              child: const Text('View Full Patient Profile'),
            ),
            if (!isTerminal) ...[
              ElevatedButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.rescheduleAppointment,
                  arguments: appt,
                ),
                child: const Text('Reschedule'),
              ),
              ElevatedButton(
                onPressed: () => Navigator.pushNamed(
                  context,
                  AppRoutes.cancelAppointment,
                  arguments: appt,
                ),
                child: const Text('Cancel Visit'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _ContractCancelScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final Map<String, dynamic>? appointment;

  const _ContractCancelScreen({required this.router, required this.appointment});

  @override
  State<_ContractCancelScreen> createState() => _ContractCancelScreenState();
}

class _ContractCancelScreenState extends State<_ContractCancelScreen> {
  String _selectedReason = 'Clinical Conflict / Physician Unavailable';
  final TextEditingController _remarksCtrl = TextEditingController();
  bool _returnReferral = false;

  @override
  void dispose() {
    _remarksCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final appt = widget.appointment;
    if (appt == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Cancel Appointment')),
        body: const Center(child: Text('Appointment unavailable')),
      );
    }

    final pat = (appt['patient'] as Map<String, dynamic>?) ?? {};
    final patName = pat['fullName']?.toString() ?? 'Unknown Patient';
    final fac = appt['facility'] as Map<String, dynamic>?;
    final room = appt['facilityRoom'] as Map<String, dynamic>?;
    final startUtc = appt['startAtUtc']?.toString();
    final endUtc = appt['endAtUtc']?.toString();
    final dur = appt['durationMinutes'];
    final referral = appt['referral'] as Map<String, dynamic>?;
    final refDoc = referral?['referringDoctor'] as Map<String, dynamic>?;
    final showReturnReferral =
        appt['bookingSource'] == 'REFERRAL' && referral != null && refDoc != null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Cancel Appointment'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PatientAvatarHelper.buildAvatar(
                  name: patName,
                  photoUrl: pat['photoUrl']?.toString(),
                ),
                const SizedBox(width: 8),
                Text(patName),
              ],
            ),
            if (startUtc != null) Text(_formatDateTimeSummary(startUtc, endUtc, dur)),
            if (appt['isVirtual'] == true)
              const Text('Virtual Consultation')
            else if (fac != null) ...[
              Text(fac['name'].toString()),
              Text(room != null ? room['roomNumber'].toString() : 'Room not assigned'),
            ],
            DropdownButton<String>(
              value: _selectedReason,
              items: const [
                DropdownMenuItem(
                  value: 'Clinical Conflict / Physician Unavailable',
                  child: Text('Clinical Conflict / Physician Unavailable'),
                ),
                DropdownMenuItem(
                  value: 'Patient Mutual Request',
                  child: Text('Patient Mutual Request'),
                ),
              ],
              onChanged: (v) {
                if (v != null) setState(() => _selectedReason = v);
              },
            ),
            TextField(
              key: const Key('cancel_explanation_field'),
              controller: _remarksCtrl,
              decoration: const InputDecoration(hintText: 'Optional explanation'),
            ),
            if (showReturnReferral)
              CheckboxListTile(
                key: const Key('return_referral_checkbox'),
                value: _returnReferral,
                onChanged: (v) => setState(() => _returnReferral = v ?? false),
                title: Text('Return referral to ${refDoc['fullName']}'),
              ),
            ElevatedButton(
              onPressed: () {
                Navigator.pushNamed(
                  context,
                  AppRoutes.cancellationConfirmation,
                  arguments: {
                    'appointment': appt,
                    'reason': _selectedReason,
                    'remarks': _remarksCtrl.text.trim(),
                    'returnReferral': showReturnReferral && _returnReferral,
                  },
                );
              },
              child: const Text('Continue'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractCancelConfirmationScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final Map<String, dynamic> args;

  const _ContractCancelConfirmationScreen({required this.router, required this.args});

  @override
  State<_ContractCancelConfirmationScreen> createState() =>
      _ContractCancelConfirmationScreenState();
}

class _ContractCancelConfirmationScreenState extends State<_ContractCancelConfirmationScreen> {
  bool _isSubmitting = false;
  String? _error;

  Future<void> _submit() async {
    if (_isSubmitting) return;
    final appt = widget.args['appointment'] as Map<String, dynamic>?;
    if (appt == null) return;
    setState(() {
      _isSubmitting = true;
      _error = null;
    });
    try {
      final res = await widget.router.cancelAppointment(appt['id'].toString(), {
        'cancellationReason': widget.args['reason'],
        if ((widget.args['remarks']?.toString().isNotEmpty ?? false))
          'remarks': widget.args['remarks'],
        if (widget.args['returnReferral'] == true) 'returnReferral': true,
      });
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.appointmentCancelled,
        arguments: res,
      );
    } catch (e) {
      if (mounted) {
        setState(() {
          _isSubmitting = false;
          _error = e.toString();
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final appt = (widget.args['appointment'] as Map<String, dynamic>?) ?? {};
    final pat = (appt['patient'] as Map<String, dynamic>?) ?? {};
    final startUtc = appt['startAtUtc']?.toString();
    final endUtc = appt['endAtUtc']?.toString();

    return Scaffold(
      appBar: AppBar(title: const Text('Cancellation Confirmation')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(pat['fullName']?.toString() ?? ''),
            if (startUtc != null)
              Text(_formatDateTimeSummary(startUtc, endUtc, appt['durationMinutes'])),
            Text(widget.args['reason']?.toString() ?? ''),
            Text(widget.args['remarks']?.toString() ?? ''),
            if (_error != null) Text('Cancellation failed: $_error', key: const Key('cancel_error')),
            ElevatedButton(
              onPressed: _isSubmitting ? null : _submit,
              child: const Text('Confirm Cancellation'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractCancelledScreen extends StatelessWidget {
  final Map<String, dynamic> args;
  const _ContractCancelledScreen({required this.args});

  @override
  Widget build(BuildContext context) {
    final appt = (args['appointment'] as Map<String, dynamic>?) ?? {};
    final dispatch = (args['dispatchStatus'] as Map<String, dynamic>?) ?? {};
    final pat = (appt['patient'] as Map<String, dynamic>?) ?? {};

    return Scaffold(
      appBar: AppBar(title: const Text('Appointment Cancelled')),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Status: ${appt['status']}'),
            Text(pat['fullName']?.toString() ?? ''),
            Text('Cancelled At: ${appt['cancelledAt'] ?? ''}'),
            if (dispatch['patientNotified'] == true) const Text('In-app patient notification sent'),
            if (dispatch['referralReturned'] == true)
              Text(
                'Returned to ${appt['referral']?['referringDoctor']?['fullName'] ?? ''}',
              ),
            ElevatedButton(
              onPressed: () => Navigator.popUntil(
                context,
                (r) =>
                    r.settings.name == AppRoutes.appointmentsOverview ||
                    r.settings.name == AppRoutes.dashboard ||
                    r.isFirst,
              ),
              child: const Text('Done'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ContractRescheduleScreen extends StatelessWidget {
  final ContractBackendRouter router;
  final Map<String, dynamic>? appointment;

  const _ContractRescheduleScreen({required this.router, required this.appointment});

  @override
  Widget build(BuildContext context) {
    final appt = appointment;
    if (appt == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Reschedule Appointment')),
        body: const Center(child: Text('Appointment unavailable')),
      );
    }
    final pat = (appt['patient'] as Map<String, dynamic>?) ?? {};
    final patName = pat['fullName']?.toString() ?? 'Unknown Patient';
    final dur = appt['durationMinutes'];
    final startUtc = appt['startAtUtc']?.toString();
    final slots = router.availableSlotsByDate['2026-12-20'] ?? [];

    return Scaffold(
      appBar: AppBar(
        title: const Text('Reschedule Appointment'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                PatientAvatarHelper.buildAvatar(
                  name: patName,
                  photoUrl: pat['photoUrl']?.toString(),
                ),
                const SizedBox(width: 8),
                Text(patName),
              ],
            ),
            Text(dur != null ? '$dur Mins' : 'Duration unavailable'),
            if (startUtc != null)
              Text(_formatDateTimeSummary(startUtc, appt['endAtUtc']?.toString(), dur)),
            if (slots.isEmpty)
              const Text('No available slots')
            else
              for (final s in slots)
                ElevatedButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.selectNewSlot,
                    arguments: {'appointment': appt, 'slot': s},
                  ),
                  child: Text('${s['startTime']} – ${s['endTime']}'),
                ),
          ],
        ),
      ),
    );
  }
}

class _ContractSelectSlotScreen extends StatelessWidget {
  final ContractBackendRouter router;
  final Map<String, dynamic> args;
  const _ContractSelectSlotScreen({required this.router, required this.args});

  @override
  Widget build(BuildContext context) {
    final appt = args['appointment'] as Map<String, dynamic>?;
    final slot = args['slot'] as Map<String, dynamic>?;
    return Scaffold(
      appBar: AppBar(title: const Text('Select New Slot')),
      body: slot == null
          ? const Center(child: Text('No available slots'))
          : Column(
              children: [
                Text('${slot['date']} ${slot['startTime']} – ${slot['endTime']}'),
                ElevatedButton(
                  onPressed: () => Navigator.pushNamed(
                    context,
                    AppRoutes.reviewReschedule,
                    arguments: {'appointment': appt, 'slot': slot},
                  ),
                  child: const Text('Review Reschedule'),
                ),
              ],
            ),
    );
  }
}

class _ContractReviewRescheduleScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final Map<String, dynamic> args;
  const _ContractReviewRescheduleScreen({required this.router, required this.args});

  @override
  State<_ContractReviewRescheduleScreen> createState() =>
      _ContractReviewRescheduleScreenState();
}

class _ContractReviewRescheduleScreenState extends State<_ContractReviewRescheduleScreen> {
  String? _error;

  Future<void> _confirm() async {
    final appt = widget.args['appointment'] as Map<String, dynamic>?;
    final slot = widget.args['slot'] as Map<String, dynamic>?;
    if (appt == null || slot == null) {
      setState(() => _error = 'Missing reschedule arguments');
      return;
    }
    try {
      final updated = await widget.router.rescheduleAppointment(appt['id'].toString(), {
        'appointmentDate': slot['date'],
        'startTime': slot['startTime'],
        'endTime': slot['endTime'],
        'startAtUtc': slot['startAtUtc'],
        'endAtUtc': slot['endAtUtc'],
        'durationMinutes': appt['durationMinutes'],
      });
      if (!mounted) return;
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.rescheduleSuccess,
        arguments: updated,
      );
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final appt = (widget.args['appointment'] as Map<String, dynamic>?) ?? {};
    final slot = (widget.args['slot'] as Map<String, dynamic>?) ?? {};
    final fac = appt['facility'] as Map<String, dynamic>?;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Review Reschedule'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Column(
        children: [
          Text(appt['isVirtual'] == true ? 'Virtual Consultation' : (fac?['name']?.toString() ?? 'Not assigned')),
          Text('${slot['date'] ?? ''} ${slot['startTime'] ?? ''} – ${slot['endTime'] ?? ''}'),
          Text('${appt['durationMinutes'] ?? '--'} Mins'),
          if (_error != null) Text('Reschedule failed: $_error'),
          ElevatedButton(onPressed: _confirm, child: const Text('Confirm Reschedule')),
        ],
      ),
    );
  }
}

class _ContractRescheduleSuccessScreen extends StatelessWidget {
  final Map<String, dynamic> args;
  const _ContractRescheduleSuccessScreen({required this.args});

  @override
  Widget build(BuildContext context) {
    final fac = args['facility'] as Map<String, dynamic>?;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Reschedule Confirmed'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Column(
        children: [
          Text(args['isVirtual'] == true ? 'Virtual Consultation' : (fac?['name']?.toString() ?? 'Not assigned')),
          Text('${args['appointmentDate']} ${args['startTime']} – ${args['endTime']}'),
          Text('${args['durationMinutes'] ?? '--'} Mins'),
        ],
      ),
    );
  }
}

class _ContractReferralDetailsScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final String? referralId;
  const _ContractReferralDetailsScreen({required this.router, required this.referralId});

  @override
  State<_ContractReferralDetailsScreen> createState() =>
      _ContractReferralDetailsScreenState();
}

class _ContractReferralDetailsScreenState extends State<_ContractReferralDetailsScreen> {
  Map<String, dynamic>? _ref;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.router.fetchReferralById(widget.referralId);
      if (mounted) setState(() => _ref = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Referral Details')),
        body: Center(child: Text('Referral unavailable: $_error')),
      );
    }
    final r = _ref;
    if (r == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final doc = r['referringDoctor'] as Map<String, dynamic>?;
    final atts = (r['attachments'] as List?) ?? [];
    return Scaffold(
      appBar: AppBar(
        title: const Text('Referral Details'),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(r['referralNumber']?.toString() ?? ''),
          Text(doc?['fullName']?.toString() ?? 'Referring clinician unavailable'),
          if (atts.isEmpty)
            const Text('No referral documents attached')
          else
            for (final a in atts) Text(a['fileName'].toString()),
        ],
      ),
    );
  }
}

class _ContractPatientScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final String? patientId;
  final bool isProfile;
  const _ContractPatientScreen({
    required this.router,
    required this.patientId,
    required this.isProfile,
  });

  @override
  State<_ContractPatientScreen> createState() => _ContractPatientScreenState();
}

class _ContractPatientScreenState extends State<_ContractPatientScreen> {
  Map<String, dynamic>? _patient;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (widget.patientId == null || widget.patientId!.isEmpty) {
      setState(() => _error = 'Patient ID unavailable');
      return;
    }
    try {
      final data = await widget.router.fetchPatientById(widget.patientId!);
      if (mounted) setState(() => _patient = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    final title = widget.isProfile ? 'Patient Profile' : 'Patient Summary';
    if (_error != null) {
      return Scaffold(
        appBar: AppBar(title: Text(title)),
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text('Error loading patient: $_error'),
              ElevatedButton(onPressed: _load, child: const Text('Retry')),
            ],
          ),
        ),
      );
    }
    final p = _patient;
    if (p == null) return const Scaffold(body: Center(child: CircularProgressIndicator()));
    final name = p['fullName']?.toString() ?? 'Unknown Patient';
    final ec = p['emergencyContact'] as Map<String, dynamic>?;
    final ins = p['insuranceSummary'] as Map<String, dynamic>?;
    final alerts = (p['clinicalAlerts'] as List?) ?? [];
    final token = ApiConstants.baseUrl; // reference ApiConstants cleanly

    return Scaffold(
      appBar: AppBar(
        title: Text(title),
        actions: const [DoctorAvatarWidget(size: 36)],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          PatientAvatarHelper.buildAvatar(
            name: name,
            photoUrl: p['photoUrl']?.toString(),
          ),
          Text(name),
          Text('Endpoint base: $token', style: const TextStyle(fontSize: 10)),
          if (ins != null && ins['hasActiveInsurance'] == true)
            Text(ins['providerName'].toString())
          else
            const Text('No active insurance on file'),
          if (ec == null)
            const Text('No emergency contact on file')
          else ...[
            Text('${ec['name']}'),
            ElevatedButton(
              onPressed: (ec['phone']?.toString().trim().isNotEmpty ?? false)
                  ? () {
                      const MethodChannel(E2eMethodChannelSpy.dialerChannel).invokeMethod(
                        'dial',
                        {'uri': 'tel:${ec['phone']}'},
                      );
                    }
                  : null,
              child: const Text('Call Emergency Contact'),
            ),
          ],
          for (final al in alerts)
            Text('${al['label']} • ${al['severity']} • ${al['source']}'),
        ],
      ),
    );
  }
}

class _ContractMedicalRecordScreen extends StatefulWidget {
  final ContractBackendRouter router;
  final String recordId;
  const _ContractMedicalRecordScreen({required this.router, required this.recordId});

  @override
  State<_ContractMedicalRecordScreen> createState() =>
      _ContractMedicalRecordScreenState();
}

class _ContractMedicalRecordScreenState extends State<_ContractMedicalRecordScreen> {
  Map<String, dynamic>? _rec;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await widget.router.fetchRecordById(widget.recordId);
      if (mounted) setState(() => _rec = data);
    } catch (e) {
      if (mounted) setState(() => _error = e.toString());
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Medical Record Details')),
      body: _error != null
          ? Center(child: Text('Access denied or record unavailable: $_error'))
          : (_rec == null
              ? const Center(child: CircularProgressIndicator())
              : Text(_rec!['title'].toString())),
    );
  }
}

/// Ensures SessionService is readable during contract harness journeys.
Future<String?> readActiveDoctorToken() => SessionService().getAccessToken();
