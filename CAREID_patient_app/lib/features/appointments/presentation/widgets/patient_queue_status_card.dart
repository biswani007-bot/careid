import 'dart:async';
import 'package:flutter/material.dart';
import 'package:socket_io_client/socket_io_client.dart' as io;
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/session/session_manager.dart';

/// Privacy-safe live queue status card for a patient's Consultation Window booking.
/// Displays ONLY the authenticated patient's queue number, patients ahead, ETA range,
/// and non-binding estimate disclaimer.
/// Connects to `/queue` Socket.IO namespace with JWT auth and monotonic `queueVersion`
/// guard, falling back gracefully to manual refresh / pull-to-reload if disconnected.
class PatientQueueStatusCard extends StatefulWidget {
  final String appointmentId;

  const PatientQueueStatusCard({
    super.key,
    required this.appointmentId,
  });

  @override
  State<PatientQueueStatusCard> createState() => _PatientQueueStatusCardState();
}

class _PatientQueueStatusCardState extends State<PatientQueueStatusCard> {
  Map<String, dynamic>? _status;
  bool _loading = true;
  String? _error;
  int _queueVersion = -1;
  io.Socket? _socket;

  @override
  void initState() {
    super.initState();
    _load();
    _connectSocket();
  }

  @override
  void dispose() {
    _socket?.off('connect');
    _socket?.off('reconnect');
    _socket?.off('patient_queue_update');
    _socket?.disconnect();
    _socket?.dispose();
    _socket = null;
    super.dispose();
  }

  String _socketOrigin() {
    final uri = Uri.tryParse(ApiConstants.baseUrl);
    if (uri == null) return 'https://careapi.vnvision.in';
    final portPart = uri.hasPort ? ':${uri.port}' : '';
    return '${uri.scheme}://${uri.host}$portPart';
  }

  void _connectSocket() {
    final token = SessionManager.instance.accessToken;
    if (token == null || token.isEmpty || _socket != null) return;

    final socket = io.io(
      '${_socketOrigin()}/queue',
      io.OptionBuilder()
          .setTransports(['websocket'])
          .setAuth({'token': token})
          .enableReconnection()
          .build(),
    );

    void subscribe() {
      socket.emit('join_appointment_queue', {'appointmentId': widget.appointmentId});
    }

    socket.onConnect((_) {
      subscribe();
    });

    socket.onReconnect((_) {
      subscribe();
      unawaited(_load());
    });

    socket.on('patient_queue_update', (raw) {
      if (!mounted || raw is! Map) return;
      final data = Map<String, dynamic>.from(raw);
      if (data['appointmentId']?.toString() != widget.appointmentId) return;
      final incomingVersion = (data['queueVersion'] as num?)?.toInt() ?? 0;
      if (incomingVersion < _queueVersion) return; // Ignore stale out-of-order events
      setState(() {
        _queueVersion = incomingVersion;
        _status = {
          ...?_status,
          ...data,
        };
        _loading = false;
        _error = null;
      });
    });

    _socket = socket;
  }

  Future<void> _load() async {
    if (!mounted) return;
    if (_status == null) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final res = await ApiClient.instance.get(
        '/queue/appointments/${widget.appointmentId}/status',
      );
      if (!mounted) return;
      if (res.isSuccess && res.data is Map) {
        final next = Map<String, dynamic>.from(res.data as Map);
        final incomingVersion = (next['queueVersion'] as num?)?.toInt() ?? 0;
        if (incomingVersion >= _queueVersion) {
          setState(() {
            _queueVersion = incomingVersion;
            _status = next;
            _loading = false;
            _error = null;
          });
        }
      } else {
        setState(() {
          _error = res.errorMessage ?? 'Unable to load queue status.';
          _loading = false;
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to load queue status.';
        _loading = false;
      });
    }
  }

  String _formatIsoTime(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '--:--';
    final h12 = dt.hour == 0 ? 12 : (dt.hour > 12 ? dt.hour - 12 : dt.hour);
    final period = dt.hour >= 12 ? 'PM' : 'AM';
    return '${h12.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')} $period';
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 8),
        child: LinearProgressIndicator(minHeight: 2),
      );
    }
    if (_error != null || _status == null) {
      return const SizedBox.shrink();
    }

    final rawQueueNumber = _status!['queueNumber'];
    final int? queueNumber = rawQueueNumber is num
        ? rawQueueNumber.toInt()
        : int.tryParse(rawQueueNumber?.toString().trim() ?? '');
    // Hide the entire Queue Token card when there is no valid positive queue assignment.
    if (queueNumber == null || queueNumber <= 0) {
      return const SizedBox.shrink();
    }

    final patientsAheadRaw = _status!['patientsAhead'];
    final int patientsAhead = patientsAheadRaw is num
        ? patientsAheadRaw.toInt()
        : (int.tryParse(patientsAheadRaw?.toString() ?? '') ?? 0);
    final delayMin = (_status!['delayMinutes'] as num?)?.toInt() ?? 0;
    final etaStartRaw = _status!['etaStartUtc']?.toString();
    final etaEndRaw = _status!['etaEndUtc']?.toString();
    final etaStart = _formatIsoTime(etaStartRaw);
    final etaEnd = _formatIsoTime(etaEndRaw);
    final hasValidEta = etaStart != '--:--' && etaEnd != '--:--';
    final disclaimer = _status!['estimatedRangeDisclaimer']?.toString() ??
        'Estimated consultation time range. Actual start time may shift.';

    return Container(
      margin: const EdgeInsets.only(top: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF0F9FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFBAE6FD)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Queue Token #$queueNumber',
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF0C4A6E),
                ),
              ),
              IconButton(
                onPressed: _load,
                icon: const Icon(Icons.refresh, size: 18, color: Color(0xFF0369A1)),
                tooltip: 'Refresh queue status',
                constraints: const BoxConstraints(),
                padding: EdgeInsets.zero,
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            'Patients ahead of you: $patientsAhead',
            style: const TextStyle(fontSize: 13, color: Color(0xFF0F172A)),
          ),
          if (hasValidEta) ...[
            const SizedBox(height: 2),
            Text(
              'Estimated time: $etaStart – $etaEnd${delayMin > 0 ? ' (+${delayMin}m delay)' : ''}',
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: Color(0xFF0369A1)),
            ),
          ],
          const SizedBox(height: 6),
          Text(
            disclaimer,
            style: const TextStyle(fontSize: 11, color: Color(0xFF475569)),
          ),
        ],
      ),
    );
  }
}
