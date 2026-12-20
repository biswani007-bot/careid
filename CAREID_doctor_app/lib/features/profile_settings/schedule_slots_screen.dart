import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../appointments/live_queue_screen.dart';
import 'consultation_services_screen.dart';

class DoctorSlotItem {
  final String id;
  final String scheduleId;
  final String slotDate;
  final String startTime;
  final String endTime;
  final int durationMinutes;
  final String status;
  final String source;
  final String? consultationServiceId;
  final ConsultationServiceItem? consultationService;
  final String? notes;
  final String timezone;
  final String slotMode;
  final int maxCapacity;
  final int bookedCount;
  final int remainingCapacity;
  final int delayMinutes;
  final String queueStatus;

  DoctorSlotItem({
    required this.id,
    required this.scheduleId,
    required this.slotDate,
    required this.startTime,
    required this.endTime,
    required this.durationMinutes,
    required this.status,
    required this.source,
    this.consultationServiceId,
    this.consultationService,
    this.notes,
    required this.timezone,
    this.slotMode = 'FIXED_SLOT',
    this.maxCapacity = 1,
    this.bookedCount = 0,
    this.remainingCapacity = 1,
    this.delayMinutes = 0,
    this.queueStatus = 'NOT_STARTED',
  });

  factory DoctorSlotItem.fromJson(Map<String, dynamic> json, {String fallbackTimezone = 'UTC'}) {
    final svcMap = json['consultationService'] is Map
        ? Map<String, dynamic>.from(json['consultationService'] as Map)
        : null;
    final maxCap = (json['maxCapacity'] as num?)?.toInt() ?? 1;
    final booked = (json['bookedCount'] as num?)?.toInt() ?? 0;
    return DoctorSlotItem(
      id: json['id']?.toString() ?? '',
      scheduleId: json['scheduleId']?.toString() ?? '',
      slotDate: json['slotDate']?.toString().split('T').first ?? '',
      startTime: json['startTime']?.toString() ?? '',
      endTime: json['endTime']?.toString() ?? '',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 30,
      status: json['status']?.toString().toUpperCase() ?? 'AVAILABLE',
      source: json['source']?.toString().toUpperCase() ?? 'GENERATED',
      consultationServiceId: json['consultationServiceId']?.toString(),
      consultationService: svcMap != null ? ConsultationServiceItem.fromJson(svcMap) : null,
      notes: json['notes']?.toString(),
      timezone: json['timezone']?.toString() ?? fallbackTimezone,
      slotMode: json['slotMode']?.toString().toUpperCase() ?? 'FIXED_SLOT',
      maxCapacity: maxCap,
      bookedCount: booked,
      remainingCapacity: (json['remainingCapacity'] as num?)?.toInt() ?? (maxCap - booked).clamp(0, maxCap),
      delayMinutes: (json['delayMinutes'] as num?)?.toInt() ?? 0,
      queueStatus: json['queueStatus']?.toString().toUpperCase() ?? 'NOT_STARTED',
    );
  }
}

class ScheduleSlotsScreen extends StatefulWidget {
  const ScheduleSlotsScreen({super.key});

  @override
  State<ScheduleSlotsScreen> createState() => _ScheduleSlotsScreenState();
}

class _ScheduleSlotsScreenState extends State<ScheduleSlotsScreen> {
  final ApiClient _api = ApiClient();
  List<DoctorSlotItem> _slots = [];
  List<ConsultationServiceItem> _services = [];
  String? _scheduleId;
  String _timezone = 'UTC';
  String _sourceFilter = 'ALL';
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadData();
  }

  Future<void> _loadData() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final now = DateTime.now();
      final fromDate = now.toIso8601String().split('T').first;
      final toDate = now.add(const Duration(days: 30)).toIso8601String().split('T').first;

      final results = await Future.wait([
        _api.get<Map<String, dynamic>>(
          ApiConstants.schedulesMeSlots,
          queryParameters: {'fromDate': fromDate, 'toDate': toDate},
        ),
        _api.get<List<dynamic>>(ApiConstants.doctorsMeConsultationServices),
      ]);

      final slotsPayload = results[0].data as Map<String, dynamic>? ?? {};
      final tz = slotsPayload['timezone']?.toString() ?? 'UTC';
      final rawSlots = (slotsPayload['slots'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => DoctorSlotItem.fromJson(Map<String, dynamic>.from(e), fallbackTimezone: tz))
          .toList();

      final rawServices = (results[1].data as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => ConsultationServiceItem.fromJson(Map<String, dynamic>.from(e)))
          .where((s) => s.isActive)
          .toList();

      if (mounted) {
        setState(() {
          _scheduleId = slotsPayload['scheduleId']?.toString();
          _timezone = tz;
          _slots = rawSlots;
          _services = rawServices;
          _isLoading = false;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e.toString();
          _isLoading = false;
        });
      }
    }
  }

  String _formatTimeOfDay(TimeOfDay t) =>
      '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

  String _addMinutesToTime(String hhmm, int minutes) {
    final parts = hhmm.split(':');
    final h = int.tryParse(parts[0]) ?? 10;
    final m = int.tryParse(parts.length > 1 ? parts[1] : '0') ?? 0;
    final total = (h * 60 + m + minutes).clamp(0, 23 * 60 + 59);
    return '${(total ~/ 60).toString().padLeft(2, '0')}:${(total % 60).toString().padLeft(2, '0')}';
  }

  Future<void> _openSlotDialog({DoctorSlotItem? existing}) async {
    if (_services.isEmpty) {
      if (!mounted) return;
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('No Active Consultation Services'),
          content: const Text(
            'Create and activate a consultation service before adding manual slots.',
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Close')),
            ElevatedButton(
              onPressed: () {
                Navigator.pop(ctx);
                Navigator.pushNamed(context, AppRoutes.consultationServices);
              },
              child: const Text('Go to Services'),
            ),
          ],
        ),
      );
      return;
    }

    String selectedServiceId = existing?.consultationServiceId ?? _services.first.id;
    if (!_services.any((s) => s.id == selectedServiceId)) {
      selectedServiceId = _services.first.id;
    }
    DateTime selectedDate = existing != null
        ? (DateTime.tryParse(existing.slotDate) ?? DateTime.now().add(const Duration(days: 1)))
        : DateTime.now().add(const Duration(days: 1));
    String startTime = existing?.startTime ?? '10:00';
    final initialSvc = _services.firstWhere((s) => s.id == selectedServiceId);
    String endTime = existing?.endTime ?? _addMinutesToTime(startTime, initialSvc.durationMinutes);
    String slotMode = existing?.slotMode ?? 'FIXED_SLOT';
    final maxCapacityController = TextEditingController(
      text: (existing != null && existing.slotMode == 'CONSULTATION_WINDOW')
          ? existing.maxCapacity.toString()
          : '10',
    );
    final notesController = TextEditingController(text: existing?.notes ?? '');

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final currentSvc = _services.firstWhere(
            (s) => s.id == selectedServiceId,
            orElse: () => _services.first,
          );
          return Padding(
            padding: EdgeInsets.only(
              left: 20,
              right: 20,
              top: 20,
              bottom: MediaQuery.of(ctx).viewInsets.bottom + 20,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    existing != null ? 'Edit Manual Slot' : 'Create Manual Slot',
                    style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    initialValue: selectedServiceId,
                    decoration: const InputDecoration(
                      labelText: 'Consultation Service',
                      border: OutlineInputBorder(),
                    ),
                    items: _services
                        .map(
                          (s) => DropdownMenuItem(
                            value: s.id,
                            child: Text(
                              '${s.name} (${s.durationMinutes}m · ${s.currency} ${s.price.toStringAsFixed(2)})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        )
                        .toList(),
                    onChanged: (val) {
                      if (val == null) return;
                      final svc = _services.firstWhere((s) => s.id == val);
                      setModalState(() {
                        selectedServiceId = val;
                        if (slotMode != 'CONSULTATION_WINDOW') {
                          endTime = _addMinutesToTime(startTime, svc.durationMinutes);
                        }
                      });
                    },
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Mode: ${currentSvc.consultationType} · Duration: ${currentSvc.durationMinutes} min · Fee: ${currentSvc.currency} ${currentSvc.price.toStringAsFixed(2)} · TZ: $_timezone',
                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: ctx,
                              initialDate: selectedDate,
                              firstDate: DateTime.now(),
                              lastDate: DateTime.now().add(const Duration(days: 180)),
                            );
                            if (picked != null) {
                              setModalState(() => selectedDate = picked);
                            }
                          },
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(selectedDate.toIso8601String().split('T').first),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () async {
                            final parts = startTime.split(':');
                            final picked = await showTimePicker(
                              context: ctx,
                              initialTime: TimeOfDay(
                                hour: int.tryParse(parts[0]) ?? 10,
                                minute: int.tryParse(parts[1]) ?? 0,
                              ),
                            );
                            if (picked != null) {
                              final nextStart = _formatTimeOfDay(picked);
                              setModalState(() {
                                startTime = nextStart;
                                if (slotMode != 'CONSULTATION_WINDOW') {
                                  endTime = _addMinutesToTime(nextStart, currentSvc.durationMinutes);
                                }
                              });
                            }
                          },
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text('$startTime - $endTime'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'Slot Mode',
                    style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 6),
                  SegmentedButton<String>(
                    segments: const [
                      ButtonSegment(value: 'FIXED_SLOT', label: Text('Fixed Slot')),
                      ButtonSegment(value: 'CONSULTATION_WINDOW', label: Text('Consultation Window')),
                    ],
                    selected: {slotMode},
                    onSelectionChanged: (sel) {
                      final next = sel.first;
                      setModalState(() {
                        slotMode = next;
                        if (next == 'CONSULTATION_WINDOW' && endTime == _addMinutesToTime(startTime, currentSvc.durationMinutes)) {
                          endTime = _addMinutesToTime(startTime, 120);
                        }
                      });
                    },
                  ),
                  if (slotMode == 'CONSULTATION_WINDOW') ...[
                    const SizedBox(height: 12),
                    TextField(
                      controller: maxCapacityController,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Maximum Patients (1–100)',
                        helperText: 'Patients book this window and receive a queue number & live ETA.',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        onPressed: () async {
                          final parts = endTime.split(':');
                          final picked = await showTimePicker(
                            context: ctx,
                            initialTime: TimeOfDay(
                              hour: int.tryParse(parts[0]) ?? 12,
                              minute: int.tryParse(parts[1]) ?? 0,
                            ),
                          );
                          if (picked != null) {
                            setModalState(() => endTime = _formatTimeOfDay(picked));
                          }
                        },
                        icon: const Icon(Icons.schedule, size: 16),
                        label: Text('Change Window End Time ($endTime)'),
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: notesController,
                    decoration: const InputDecoration(
                      labelText: 'Notes (Optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF006666),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      onPressed: _isSaving
                          ? null
                          : () async {
                              final parsedCap = int.tryParse(maxCapacityController.text.trim()) ?? 0;
                              if (slotMode == 'CONSULTATION_WINDOW' && (parsedCap < 1 || parsedCap > 100)) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Maximum Patients must be between 1 and 100.'),
                                    backgroundColor: Colors.red,
                                  ),
                                );
                                return;
                              }
                              setModalState(() => _isSaving = true);
                              try {
                                final body = <String, dynamic>{
                                  if (existing == null && _scheduleId != null) 'scheduleId': _scheduleId,
                                  'slotDate': selectedDate.toIso8601String().split('T').first,
                                  'startTime': startTime,
                                  'endTime': endTime,
                                  'consultationServiceId': selectedServiceId,
                                  'slotMode': slotMode,
                                  if (slotMode == 'CONSULTATION_WINDOW') 'maxCapacity': parsedCap,
                                  if (notesController.text.trim().isNotEmpty)
                                    'notes': notesController.text.trim(),
                                };
                                if (existing != null) {
                                  await _api.patch(ApiConstants.scheduleMeSlotById(existing.id), body: body);
                                } else {
                                  await _api.post(ApiConstants.schedulesMeSlots, body: body);
                                }
                                if (ctx.mounted) Navigator.pop(ctx);
                                await _loadData();
                              } catch (e) {
                                if (mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
                                  );
                                }
                              } finally {
                                if (mounted) setModalState(() => _isSaving = false);
                              }
                            },
                      child: Text(existing != null ? 'Save Slot Changes' : 'Create Manual Slot'),
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _cancelSlot(DoctorSlotItem slot) async {
    try {
      await _api.delete('${ApiConstants.scheduleMeSlotById(slot.id)}?reason=Cancelled%20from%20Doctor%20App');
      if (mounted) {
        setState(() => _slots.removeWhere((s) => s.id == slot.id));
      }
      await _loadData();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(e.toString()), backgroundColor: Colors.red),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final visibleSlots = _slots.where((s) {
      if (s.status == 'CANCELLED') return false;
      if (_sourceFilter == 'ALL') return true;
      return s.source == _sourceFilter;
    }).toList();

    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        title: const Text('Schedule & Manual Slots'),
        backgroundColor: Colors.white,
        foregroundColor: const Color(0xFF0F172A),
        elevation: 0.5,
        actions: [
          IconButton(
            onPressed: _loadData,
            icon: const Icon(Icons.refresh),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        backgroundColor: const Color(0xFF006666),
        foregroundColor: Colors.white,
        onPressed: () => _openSlotDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Create Manual Slot'),
      ),
      body: _isLoading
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
                        ElevatedButton(onPressed: _loadData, child: const Text('Retry')),
                      ],
                    ),
                  ),
                )
              : RefreshIndicator(
                  onRefresh: _loadData,
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      Row(
                        children: [
                          for (final src in const ['ALL', 'MANUAL', 'GENERATED'])
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: ChoiceChip(
                                label: Text(src),
                                selected: _sourceFilter == src,
                                onSelected: (_) => setState(() => _sourceFilter = src),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      if (visibleSlots.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 48),
                          child: Center(
                            child: Text('No slots found. Tap Create Manual Slot to add availability.'),
                          ),
                        )
                      else
                        ...visibleSlots.map((slot) {
                          final isBooked = slot.status == 'BOOKED';
                          final isCancelled = slot.status == 'CANCELLED';
                          final canEdit = !isBooked && !isCancelled;
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: Padding(
                              padding: const EdgeInsets.all(14),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                    children: [
                                      Text(
                                        '${slot.slotDate} · ${slot.startTime}–${slot.endTime}',
                                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14),
                                      ),
                                      Row(
                                        children: [
                                          Chip(
                                            label: Text(slot.source, style: const TextStyle(fontSize: 10)),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                          const SizedBox(width: 4),
                                          Chip(
                                            label: Text(slot.status, style: const TextStyle(fontSize: 10)),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    slot.consultationService != null
                                        ? '${slot.consultationService!.name} · ${slot.consultationService!.currency} ${slot.consultationService!.price.toStringAsFixed(2)} (${slot.durationMinutes} min · ${slot.timezone})'
                                        : 'Any active service · ${slot.durationMinutes} min · ${slot.timezone}',
                                    style: const TextStyle(fontSize: 12, color: Color(0xFF475569)),
                                  ),
                                  if (slot.slotMode == 'CONSULTATION_WINDOW') ...[
                                    const SizedBox(height: 6),
                                    Wrap(
                                      spacing: 8,
                                      runSpacing: 4,
                                      children: [
                                        Chip(
                                          label: Text(
                                            'Window · ${slot.bookedCount}/${slot.maxCapacity} booked',
                                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: Color(0xFF006666)),
                                          ),
                                          backgroundColor: const Color(0xFFE6F4F4),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        Chip(
                                          label: Text(
                                            'Queue: ${slot.queueStatus}',
                                            style: const TextStyle(fontSize: 11),
                                          ),
                                          visualDensity: VisualDensity.compact,
                                        ),
                                        if (slot.delayMinutes > 0)
                                          Chip(
                                            label: Text(
                                              '+${slot.delayMinutes}m delay',
                                              style: const TextStyle(fontSize: 11, color: Color(0xFFB45309)),
                                            ),
                                            backgroundColor: const Color(0xFFFEF3C7),
                                            visualDensity: VisualDensity.compact,
                                          ),
                                      ],
                                    ),
                                  ],
                                    Row(
                                      mainAxisAlignment: MainAxisAlignment.end,
                                      children: [
                                        if (slot.slotMode == 'CONSULTATION_WINDOW')
                                          TextButton.icon(
                                            onPressed: () {
                                              Navigator.push(
                                                context,
                                                MaterialPageRoute(
                                                  builder: (_) => LiveQueueScreen(
                                                    slotId: slot.id,
                                                    windowLabel: '${slot.startTime}–${slot.endTime}',
                                                  ),
                                                ),
                                              );
                                            },
                                            icon: const Icon(Icons.queue, size: 16),
                                            label: const Text('Live Queue'),
                                          ),
                                        if (canEdit)
                                          TextButton(
                                            onPressed: () => _openSlotDialog(existing: slot),
                                            child: const Text('Edit'),
                                          ),
                                        if (canEdit)
                                          TextButton(
                                            onPressed: () => _cancelSlot(slot),
                                            child: const Text('Cancel', style: TextStyle(color: Colors.red)),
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
