import 'package:flutter/material.dart';
import '../../core/network/api_client.dart';

class LiveQueueScreen extends StatefulWidget {
  final String slotId;
  final String windowLabel;

  const LiveQueueScreen({
    super.key,
    required this.slotId,
    required this.windowLabel,
  });

  @override
  State<LiveQueueScreen> createState() => _LiveQueueScreenState();
}

class _LiveQueueScreenState extends State<LiveQueueScreen> {
  final ApiClient _api = ApiClient();
  Map<String, dynamic>? _session;
  Map<String, dynamic>? _advisory;
  Map<String, dynamic>? _prediction;
  bool _loading = true;
  bool _mutating = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final res = await _api.get<Map<String, dynamic>>('/queue/sessions/${widget.slotId}');
      Map<String, dynamic>? adv;
      try {
        final advRes = await _api.get<Map<String, dynamic>>('/queue/sessions/${widget.slotId}/advisory');
        adv = advRes.data;
      } catch (_) {}
      Map<String, dynamic>? pred;
      try {
        final predRes = await _api.get<Map<String, dynamic>>('/queue/sessions/${widget.slotId}/prediction-status');
        pred = predRes.data;
      } catch (_) {}
      if (!mounted) return;
      setState(() {
        _session = res.data;
        _advisory = adv;
        _prediction = pred;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = e.toString();
        _loading = false;
      });
    }
  }

  Future<void> _runAction(Future<dynamic> Function() action) async {
    setState(() => _mutating = true);
    try {
      await action();
      await _load();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  String _formatIsoTime(String? iso) {
    if (iso == null || iso.isEmpty) return '--:--';
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '--:--';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  Future<void> _openPolicySheet() async {
    final currentMode = _session?['queueMode']?.toString() ?? 'MANUAL';
    final rawPolicy = _session?['priorityPolicy'] is Map
        ? Map<String, dynamic>.from(_session!['priorityPolicy'] as Map)
        : <String, dynamic>{};
    String queueMode = currentMode;
    bool enableSenior = rawPolicy['enableSeniorPriority'] == true;
    bool enableAccessibility = rawPolicy['enableAccessibilityPriority'] == true;
    bool enableFollowUp = rawPolicy['enableFollowUpOptimization'] == true;

    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'SmartQueue AI Policy',
                style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 12),
              SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'MANUAL', label: Text('Manual')),
                  ButtonSegment(value: 'AUTONOMOUS', label: Text('Autonomous')),
                ],
                selected: {queueMode},
                onSelectionChanged: (s) => setSheetState(() => queueMode = s.first),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Senior-Citizen Priority Policy', style: TextStyle(fontSize: 13)),
                value: enableSenior,
                onChanged: (v) => setSheetState(() => enableSenior = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Accessibility Accommodation Policy', style: TextStyle(fontSize: 13)),
                value: enableAccessibility,
                onChanged: (v) => setSheetState(() => enableAccessibility = v),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Follow-Up Optimization', style: TextStyle(fontSize: 13)),
                value: enableFollowUp,
                onChanged: (v) => setSheetState(() => enableFollowUp = v),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF006666),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () {
                    Navigator.pop(ctx);
                    _runAction(() => _api.patch(
                          '/queue/sessions/${widget.slotId}/policy',
                          body: {
                            'queueMode': queueMode,
                            'enableSeniorPriority': enableSenior,
                            'enableAccessibilityPriority': enableAccessibility,
                            'enableFollowUpOptimization': enableFollowUp,
                          },
                        ));
                  },
                  child: const Text('Save Policy'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _openAuditSheet() async {
    try {
      final res = await _api.get<List<dynamic>>('/queue/sessions/${widget.slotId}/audit');
      final items = (res.data ?? []).whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
      if (!mounted) return;
      await showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (_) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text('Queue Audit History', style: TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              if (items.isEmpty)
                const Text('No audit events recorded yet.', style: TextStyle(color: Color(0xFF64748B)))
              else
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: items.length > 20 ? 20 : items.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final ev = items[idx];
                      return ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(ev['action']?.toString() ?? 'EVENT', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600)),
                        subtitle: Text(ev['reason']?.toString() ?? ev['performedBy']?.toString() ?? '', style: const TextStyle(fontSize: 11)),
                        trailing: Text(_formatIsoTime(ev['createdAt']?.toString()), style: const TextStyle(fontSize: 11)),
                      );
                    },
                  ),
                ),
            ],
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.toString()), backgroundColor: Colors.red));
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final entries = (_session?['entries'] as List<dynamic>? ?? [])
        .whereType<Map>()
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    final queueStatus = _session?['queueStatus']?.toString() ?? 'NOT_STARTED';
    final queueMode = _session?['queueMode']?.toString() ?? 'MANUAL';
    final booked = (_session?['bookedCount'] as num?)?.toInt() ?? 0;
    final maxCap = (_session?['maxCapacity'] as num?)?.toInt() ?? 1;
    final delayMin = (_session?['delayMinutes'] as num?)?.toInt() ?? 0;

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: Text('Live Queue · ${widget.windowLabel}'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(onPressed: _mutating ? null : _openPolicySheet, icon: const Icon(Icons.tune), tooltip: 'SmartQueue Policy'),
          IconButton(onPressed: _mutating ? null : _openAuditSheet, icon: const Icon(Icons.history), tooltip: 'Queue Audit History'),
          IconButton(onPressed: _mutating ? null : _load, icon: const Icon(Icons.refresh)),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center, style: const TextStyle(color: Colors.red)),
                        const SizedBox(height: 12),
                        ElevatedButton(onPressed: _load, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView(
                    padding: const EdgeInsets.all(16),
                    children: [
                      Card(
                        child: Padding(
                          padding: const EdgeInsets.all(14),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(
                                    'Booked: $booked / $maxCap',
                                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                                  ),
                                  Chip(
                                    label: Text(queueStatus, style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600)),
                                    backgroundColor: queueStatus == 'ACTIVE'
                                        ? const Color(0xFFD1FAE5)
                                        : const Color(0xFFE2E8F0),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 6),
                              Text(
                                'Mode: $queueMode · ${delayMin > 0 ? 'Delay offset: +$delayMin min' : 'Running on schedule'}',
                                style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                              ),
                              const SizedBox(height: 10),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  ElevatedButton(
                                    onPressed: _mutating
                                        ? null
                                        : () => _runAction(() => _api.patch(
                                              '/queue/sessions/${widget.slotId}/state',
                                              body: {'queueStatus': queueStatus == 'ACTIVE' ? 'PAUSED' : 'ACTIVE'},
                                            )),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: const Color(0xFF006666),
                                      foregroundColor: Colors.white,
                                    ),
                                    child: Text(queueStatus == 'ACTIVE' ? 'Pause Queue' : 'Start Queue'),
                                  ),
                                  for (final d in const [0, 10, 15, 30])
                                    OutlinedButton(
                                      onPressed: _mutating
                                          ? null
                                          : () => _runAction(() => _api.patch(
                                                '/queue/sessions/${widget.slotId}/delay',
                                                body: {'delayMinutes': d},
                                              )),
                                      child: Text(d == 0 ? 'On Time' : '+${d}m'),
                                    ),
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (_advisory != null) ...[
                        const SizedBox(height: 8),
                        Card(
                          color: const Color(0xFFF0F9FF),
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Operational Insight (${_advisory!['source']})',
                                  style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: Color(0xFF0369A1)),
                                ),
                                const SizedBox(height: 4),
                                Text(_advisory!['delaySummary']?.toString() ?? '', style: const TextStyle(fontSize: 12)),
                                Text(_advisory!['recommendation']?.toString() ?? '', style: const TextStyle(fontSize: 12, color: Color(0xFF334155))),
                                if (_prediction != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    'Predicted duration: ${_prediction!['predictedDurationMinutes']} min '
                                    '(${(_prediction!['confidenceRangeMinutes'] as Map?)?['lower'] ?? '-'}–${(_prediction!['confidenceRangeMinutes'] as Map?)?['upper'] ?? '-'} min) '
                                    '· ${_prediction!['predictionSource'] ?? 'BASELINE'}',
                                    style: const TextStyle(fontSize: 11, color: Color(0xFF0F766E), fontWeight: FontWeight.w600),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),
                      if (entries.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 40),
                          child: Center(child: Text('No patients booked in this consultation window yet.')),
                        )
                      else
                        ...entries.map((entry) {
                          final apptId = entry['appointmentId']?.toString() ?? '';
                          final status = entry['status']?.toString() ?? 'SCHEDULED';
                          final isLocked = entry['isPositionLocked'] == true;
                          final isPriority = entry['priorityLevel']?.toString() == 'DOCTOR_PRIORITY';
                          final pos = (entry['currentPosition'] as num?)?.toInt() ?? 1;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Q#${entry['queueNumber'] ?? '-'} · Pos $pos · ${entry['patientName'] ?? 'Patient'}',
                                          style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                        ),
                                      ),
                                      Chip(
                                        label: Text(status, style: const TextStyle(fontSize: 10)),
                                        visualDensity: VisualDensity.compact,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    'ETA: ${_formatIsoTime(entry['etaStartUtc']?.toString())} – ${_formatIsoTime(entry['etaEndUtc']?.toString())}'
                                    '${entry['extendsBeyondWindow'] == true ? ' (Beyond window)' : ''}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: entry['extendsBeyondWindow'] == true
                                          ? const Color(0xFFB45309)
                                          : const Color(0xFF475569),
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      if (status == 'SCHEDULED' || status == 'CONFIRMED')
                                        TextButton(
                                          onPressed: _mutating
                                              ? null
                                              : () => _runAction(() => _api.post('/queue/sessions/${widget.slotId}/entries/$apptId/check-in')),
                                          child: const Text('Check In'),
                                        ),
                                      if (status != 'IN_PROGRESS' && status != 'COMPLETED' && status != 'CANCELLED')
                                        TextButton(
                                          onPressed: _mutating
                                              ? null
                                              : () => _runAction(() => _api.post('/queue/sessions/${widget.slotId}/entries/$apptId/start')),
                                          child: const Text('Start'),
                                        ),
                                      if (status == 'IN_PROGRESS')
                                        TextButton(
                                          onPressed: _mutating
                                              ? null
                                              : () => _runAction(() => _api.post('/queue/sessions/${widget.slotId}/entries/$apptId/complete')),
                                          child: const Text('Complete'),
                                        ),
                                      TextButton(
                                        onPressed: _mutating
                                            ? null
                                            : () => _runAction(() => _api.patch(
                                                  '/queue/sessions/${widget.slotId}/entries/$apptId/lock',
                                                  body: {'isLocked': !isLocked},
                                                )),
                                        child: Text(isLocked ? 'Unlock' : 'Lock'),
                                      ),
                                      TextButton(
                                        onPressed: _mutating
                                            ? null
                                            : () => _runAction(() => _api.patch(
                                                  '/queue/sessions/${widget.slotId}/entries/$apptId/priority',
                                                  body: {'priorityLevel': isPriority ? 'ROUTINE' : 'DOCTOR_PRIORITY'},
                                                )),
                                        child: Text(isPriority ? 'Set Routine' : 'Priority'),
                                      ),
                                      if (pos > 1)
                                        TextButton(
                                          onPressed: _mutating
                                              ? null
                                              : () => _runAction(() => _api.patch(
                                                    '/queue/sessions/${widget.slotId}/entries/$apptId/reorder',
                                                    body: {'newPosition': pos - 1},
                                                  )),
                                          child: const Text('Move Up'),
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          );
                        }),
                    ],
                  ),
                ),
    );
  }
}
