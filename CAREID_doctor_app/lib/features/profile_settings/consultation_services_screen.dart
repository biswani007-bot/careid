import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';

class ConsultationServiceItem {
  final String id;
  final String name;
  final String consultationType;
  final int durationMinutes;
  final double price;
  final String currency;
  final String? description;
  final String? preparationInstructions;
  final bool isActive;

  ConsultationServiceItem({
    required this.id,
    required this.name,
    required this.consultationType,
    required this.durationMinutes,
    required this.price,
    required this.currency,
    this.description,
    this.preparationInstructions,
    required this.isActive,
  });

  factory ConsultationServiceItem.fromJson(Map<String, dynamic> json) {
    return ConsultationServiceItem(
      id: json['id']?.toString() ?? '',
      name: json['name']?.toString() ?? '',
      consultationType: json['consultationType']?.toString() ?? 'IN_PERSON',
      durationMinutes: (json['durationMinutes'] as num?)?.toInt() ?? 30,
      price: (json['price'] as num?)?.toDouble() ?? 0.0,
      currency: json['currency']?.toString() ?? 'USD',
      description: json['description']?.toString(),
      preparationInstructions: json['preparationInstructions']?.toString(),
      isActive: json['isActive'] == true,
    );
  }
}

class ConsultationServicesScreen extends StatefulWidget {
  const ConsultationServicesScreen({super.key});

  @override
  State<ConsultationServicesScreen> createState() =>
      _ConsultationServicesScreenState();
}

class _ConsultationServicesScreenState
    extends State<ConsultationServicesScreen> {
  final ApiClient _api = ApiClient();
  List<ConsultationServiceItem> _services = [];
  bool _isLoading = true;
  bool _isSaving = false;
  String? _error;

  static const List<String> _modes = [
    'IN_PERSON',
    'VIDEO',
    'AUDIO',
    'FOLLOW_UP',
    'HOME_VISIT',
    'PROCEDURE_CONSULT',
  ];

  @override
  void initState() {
    super.initState();
    _loadServices();
  }

  Future<void> _loadServices() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    try {
      final res = await _api.get<List<dynamic>>(
        ApiConstants.doctorsMeConsultationServices,
      );
      final items = (res.data ?? [])
          .whereType<Map>()
          .map((e) => ConsultationServiceItem.fromJson(Map<String, dynamic>.from(e)))
          .toList();
      if (mounted) {
        setState(() {
          _services = items;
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

  Future<void> _toggleStatus(ConsultationServiceItem item) async {
    setState(() => _isSaving = true);
    try {
      await _api.patch(
        ApiConstants.doctorConsultationServiceStatus(item.id),
        body: {'isActive': !item.isActive},
      );
      await _loadServices();
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to update status: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _deleteService(ConsultationServiceItem item) async {
    setState(() => _isSaving = true);
    try {
      await _api.delete(ApiConstants.doctorConsultationServiceById(item.id));
      await _loadServices();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Removed "${item.name}"')),
        );
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Failed to remove service: $e')),
        );
      }
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  Future<void> _showServiceDialog([ConsultationServiceItem? existing]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final durationCtrl = TextEditingController(
        text: (existing?.durationMinutes ?? 30).toString());
    final priceCtrl = TextEditingController(
        text: (existing?.price ?? 100.0).toStringAsFixed(2));
    final currencyCtrl =
        TextEditingController(text: existing?.currency ?? 'USD');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final prepCtrl = TextEditingController(
        text: existing?.preparationInstructions ?? '');
    String mode = existing?.consultationType ?? 'IN_PERSON';
    if (!_modes.contains(mode)) mode = 'IN_PERSON';

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDlgState) => AlertDialog(
          title: Text(existing == null
              ? 'Add Consultation Service'
              : 'Edit Consultation Service'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: nameCtrl,
                  decoration: const InputDecoration(labelText: 'Service Name'),
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: mode,
                  decoration: const InputDecoration(labelText: 'Mode'),
                  items: _modes
                      .map((m) => DropdownMenuItem(value: m, child: Text(m)))
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDlgState(() => mode = v);
                  },
                ),
                const SizedBox(height: 10),
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: durationCtrl,
                        keyboardType: TextInputType.number,
                        decoration:
                            const InputDecoration(labelText: 'Duration (min)'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: priceCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                            decimal: true),
                        decoration: const InputDecoration(labelText: 'Price'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 72,
                      child: TextField(
                        controller: currencyCtrl,
                        decoration:
                            const InputDecoration(labelText: 'Currency'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: descCtrl,
                  decoration: const InputDecoration(labelText: 'Description'),
                  maxLines: 2,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: prepCtrl,
                  decoration: const InputDecoration(
                      labelText: 'Preparation Instructions (optional)'),
                  maxLines: 2,
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Cancel'),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
              ),
              onPressed: () async {
                final name = nameCtrl.text.trim();
                final dur = int.tryParse(durationCtrl.text.trim()) ?? 0;
                final price = double.tryParse(priceCtrl.text.trim()) ?? -1;
                final currency = currencyCtrl.text.trim().toUpperCase();
                if (name.isEmpty || dur < 5 || dur > 240 || price < 0 || currency.length < 3) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                        content: Text('Enter valid name, duration (5-240), price (>=0), and currency.')),
                  );
                  return;
                }
                final payload = {
                  'name': name,
                  'consultationType': mode,
                  'durationMinutes': dur,
                  'price': price,
                  'currency': currency,
                  'description': descCtrl.text.trim(),
                  'preparationInstructions': prepCtrl.text.trim(),
                };
                try {
                  if (existing == null) {
                    await _api.post(
                        ApiConstants.doctorsMeConsultationServices,
                        body: payload);
                  } else {
                    await _api.patch(
                        ApiConstants.doctorConsultationServiceById(existing.id),
                        body: payload);
                  }
                  if (ctx.mounted) Navigator.pop(ctx, true);
                } catch (e) {
                  if (mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(content: Text('Save failed: $e')),
                    );
                  }
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved == true) {
      await _loadServices();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        title: const Text(
          'Consultation Services',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontWeight: FontWeight.w700,
            color: Color(0xFF191C1D),
          ),
        ),
        backgroundColor: Colors.white,
        elevation: 0,
        iconTheme: const IconThemeData(color: Color(0xFF28006D)),
        actions: [
          IconButton(
            onPressed: _isSaving ? null : () => _showServiceDialog(),
            icon: const Icon(Icons.add_circle_outline),
            tooltip: 'Add Consultation Service',
          ),
        ],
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
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: _loadServices,
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _services.isEmpty
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Text(
                              'No consultation services configured yet.',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 12),
                            ElevatedButton.icon(
                              onPressed: () => _showServiceDialog(),
                              icon: const Icon(Icons.add),
                              label: const Text('Add Consultation Service'),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: const Color(0xFF28006D),
                                foregroundColor: Colors.white,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : RefreshIndicator(
                      onRefresh: _loadServices,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(16),
                        itemCount: _services.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 12),
                        itemBuilder: (context, index) {
                          final svc = _services[index];
                          return Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(16),
                              border: Border.all(color: const Color(0xFFE5E7EB)),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        svc.name,
                                        style: const TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          fontSize: 16,
                                          fontWeight: FontWeight.w700,
                                          color: Color(0xFF191C1D),
                                        ),
                                      ),
                                    ),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: svc.isActive
                                            ? const Color(0xFFE6F4EA)
                                            : const Color(0xFFF3F4F6),
                                        borderRadius: BorderRadius.circular(999),
                                      ),
                                      child: Text(
                                        svc.isActive ? 'ACTIVE' : 'INACTIVE',
                                        style: TextStyle(
                                          fontSize: 11,
                                          fontWeight: FontWeight.w700,
                                          color: svc.isActive
                                              ? const Color(0xFF137333)
                                              : const Color(0xFF6B7280),
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  '${svc.consultationType} • ${svc.durationMinutes} min • ${svc.currency} ${svc.price.toStringAsFixed(2)}',
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF28006D),
                                  ),
                                ),
                                if (svc.description != null &&
                                    svc.description!.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Text(
                                    svc.description!,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      color: Color(0xFF4B5563),
                                    ),
                                  ),
                                ],
                                const SizedBox(height: 10),
                                Row(
                                  mainAxisAlignment: MainAxisAlignment.end,
                                  children: [
                                    TextButton(
                                      onPressed: _isSaving
                                          ? null
                                          : () => _showServiceDialog(svc),
                                      child: const Text('Edit'),
                                    ),
                                    TextButton(
                                      onPressed: _isSaving
                                          ? null
                                          : () => _toggleStatus(svc),
                                      child: Text(svc.isActive
                                          ? 'Deactivate'
                                          : 'Activate'),
                                    ),
                                    TextButton(
                                      onPressed: _isSaving
                                          ? null
                                          : () => _deleteService(svc),
                                      style: TextButton.styleFrom(
                                          foregroundColor: Colors.red),
                                      child: const Text('Delete'),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          );
                        },
                      ),
                    ),
    );
  }
}
