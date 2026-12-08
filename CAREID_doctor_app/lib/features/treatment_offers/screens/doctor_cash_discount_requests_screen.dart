import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../data/doctor_cash_discount_service.dart';

class DoctorCashDiscountRequestsScreen extends StatefulWidget {
  const DoctorCashDiscountRequestsScreen({super.key});

  @override
  State<DoctorCashDiscountRequestsScreen> createState() =>
      _DoctorCashDiscountRequestsScreenState();
}

class _DoctorCashDiscountRequestsScreenState
    extends State<DoctorCashDiscountRequestsScreen> {
  final DoctorCashDiscountService _service = DoctorCashDiscountService();

  bool _loading = true;
  bool _submitting = false;
  bool _initializedArgs = false;
  String? _error;
  List<Map<String, dynamic>> _requests = const [];
  Map<String, dynamic>? _selected;

  final TextEditingController _discountController =
      TextEditingController(text: '10');
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _rejectReasonController = TextEditingController();

  @override
  void initState() {
    super.initState();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedArgs) {
      _initializedArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['requestId'] != null) {
        _openDetail(args['requestId'].toString());
      } else {
        _load();
      }
    }
  }

  @override
  void dispose() {
    _discountController.dispose();
    _notesController.dispose();
    _rejectReasonController.dispose();
    super.dispose();
  }

  Future<void> _load({bool forceRefresh = false}) async {
    if (_requests.isEmpty) {
      setState(() {
        _loading = true;
        _error = null;
      });
    } else {
      setState(() => _error = null);
    }
    try {
      final list = await _service.listRequests(forceRefresh: forceRefresh);
      if (!mounted) return;
      setState(() {
        _requests = list;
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

  Future<void> _openDetail(String id, {bool forceRefresh = false}) async {
    final cachedFromList = _requests
        .where((r) => r['id']?.toString() == id)
        .firstOrNull;
    if (cachedFromList != null && !forceRefresh) {
      setState(() {
        _selected = cachedFromList;
        _error = null;
      });
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final detail = await _service.getRequestById(
        id,
        forceRefresh: forceRefresh,
      );
      if (!mounted) return;
      setState(() {
        if (detail.isNotEmpty) _selected = detail;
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

  void _updateRequestInList(Map<String, dynamic> updated) {
    final updatedId = updated['id']?.toString();
    if (updatedId == null || _requests.isEmpty) return;
    _requests = _requests
        .map((r) => r['id']?.toString() == updatedId ? updated : r)
        .toList();
  }

  Future<void> _approve() async {
    if (_selected == null || _submitting) return;
    final pct = double.tryParse(_discountController.text.trim());
    if (pct == null || pct < 0 || pct > 100) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Enter a valid discount percentage.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final updated = await _service.approveRequest(
        _selected!['id'].toString(),
        discountPercent: pct,
        doctorNotes: _notesController.text,
      );
      if (!mounted) return;
      setState(() {
        _selected = updated;
        _updateRequestInList(updated);
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _counterOffer() async {
    if (_selected == null || _submitting) return;
    const msg = 'Enter discount % and counter-offer note.';
    final pct = double.tryParse(_discountController.text.trim());
    if (pct == null || _notesController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text(msg)),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final updated = await _service.counterOfferRequest(
        _selected!['id'].toString(),
        discountPercent: pct,
        counterOfferNotes: _notesController.text,
      );
      if (!mounted) return;
      setState(() {
        _selected = updated;
        _updateRequestInList(updated);
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  Future<void> _reject() async {
    if (_selected == null || _submitting) return;
    if (_rejectReasonController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rejection reason is required.')),
      );
      return;
    }
    setState(() => _submitting = true);
    try {
      final updated = await _service.rejectRequest(
        _selected!['id'].toString(),
        rejectionReason: _rejectReasonController.text,
        doctorNotes: _notesController.text,
      );
      if (!mounted) return;
      setState(() {
        _selected = updated;
        _updateRequestInList(updated);
        _submitting = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() => _submitting = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(e.toString())),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(
        title: const Text('Cash Discount Requests'),
        backgroundColor: Colors.white,
        foregroundColor: AppColors.textPrimary,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back),
          onPressed: () {
            if (_selected != null) {
              setState(() => _selected = null);
            } else {
              Navigator.of(context).pop();
            }
          },
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh),
            onPressed: () => _selected != null
                ? _openDetail(_selected!['id'].toString(), forceRefresh: true)
                : _load(forceRefresh: true),
          ),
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
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 12),
                        ElevatedButton(
                          onPressed: () => _load(forceRefresh: true),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              : _selected != null
                  ? _buildDetail(_selected!)
                  : _buildList(),
      bottomNavigationBar: const AppBottomNav(currentIndex: 0),
    );
  }

  String _formatMoney(dynamic amount, String currency) {
    final numVal = amount is num
        ? amount.toDouble()
        : double.tryParse(amount?.toString() ?? '') ?? 0.0;
    final formatted = NumberFormat('#,##0.00').format(numVal);
    return '$currency $formatted';
  }

  String _formatDate(dynamic raw) {
    if (raw == null) return 'Pending';
    final str = raw.toString().trim();
    if (str.isEmpty) return 'Pending';
    final parsed = DateTime.tryParse(str);
    if (parsed == null) return str.split('T').first;
    return DateFormat('MMM d, yyyy').format(parsed.toLocal());
  }

  String _formatDateTime(dynamic raw) {
    if (raw == null) return '—';
    final parsed = DateTime.tryParse(raw.toString());
    if (parsed == null) return raw.toString();
    return DateFormat('MMM d, yyyy • HH:mm').format(parsed.toLocal());
  }

  String _formatPaymentPreference(dynamic pref, Map<String, dynamic> req) {
    final p = (pref?.toString() ?? '').toUpperCase();
    if (p == 'FINANCING') {
      final pkg = (req['financingPackage'] as Map?)?['name']?.toString();
      return pkg != null && pkg.isNotEmpty ? 'Financing ($pkg)' : 'Financing';
    }
    return 'Full Payment';
  }

  ({Color bg, Color fg, String label}) _statusStyle(String status) {
    switch (status) {
      case 'APPROVED':
        return (
          bg: const Color(0xFFE6FFFA),
          fg: const Color(0xFF00696B),
          label: 'APPROVED',
        );
      case 'COUNTER_OFFERED':
        return (
          bg: const Color(0xFFE0F7FA),
          fg: const Color(0xFF006971),
          label: 'COUNTER OFFERED',
        );
      case 'REJECTED':
      case 'CANCELLED':
      case 'EXPIRED':
        return (
          bg: const Color(0xFFFFEBEE),
          fg: const Color(0xFFBA1A1A),
          label: status.replaceAll('_', ' '),
        );
      case 'PENDING_SUPERVISOR_APPROVAL':
        return (
          bg: const Color(0xFFF3E8FF),
          fg: const Color(0xFF5B21B6),
          label: 'SUPERVISOR REVIEW',
        );
      default:
        return (
          bg: const Color(0xFFFFF4E5),
          fg: const Color(0xFFB45309),
          label: status.isEmpty ? 'PENDING' : status.replaceAll('_', ' '),
        );
    }
  }

  void _showDecisionSheet(Map<String, dynamic> req) {
    final status = req['status']?.toString() ?? '';
    final style = _statusStyle(status);
    final currency = req['currency']?.toString() ?? 'USD';
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Icon(Icons.verified_outlined, color: Color(0xFF28006D)),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Decision Summary',
                      style: TextStyle(
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0B1C30),
                      ),
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: style.bg,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      style.label,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: style.fg,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              _kvRow('Request Reference', req['requestNumber']?.toString() ?? '—'),
              _kvRow('Reviewed Date', _formatDateTime(req['doctorReviewedAt'])),
              if (req['approvedDiscountPercent'] != null)
                _kvRow(
                  'Approved Discount',
                  '${req['approvedDiscountPercent']}% (${_formatMoney(req['approvedDiscountAmount'], currency)})',
                ),
              if (req['finalPayableAmount'] != null)
                _kvRow(
                  'Final Payable',
                  _formatMoney(req['finalPayableAmount'], currency),
                  boldValue: true,
                ),
              if (req['doctorNotes'] != null &&
                  req['doctorNotes'].toString().trim().isNotEmpty)
                _kvRow('Doctor Notes', req['doctorNotes'].toString()),
              if (req['counterOfferNotes'] != null &&
                  req['counterOfferNotes'].toString().trim().isNotEmpty)
                _kvRow('Counter-Offer Notes', req['counterOfferNotes'].toString()),
              if (req['rejectionReason'] != null &&
                  req['rejectionReason'].toString().trim().isNotEmpty)
                _kvRow('Rejection Reason', req['rejectionReason'].toString()),
              if (req['supervisorNotes'] != null &&
                  req['supervisorNotes'].toString().trim().isNotEmpty)
                _kvRow('Supervisor Notes', req['supervisorNotes'].toString()),
              _kvRow(
                'Patient Terms Acceptance',
                req['patientAcceptedAt'] != null
                    ? 'Accepted on ${_formatDateTime(req['patientAcceptedAt'])}'
                    : 'Not accepted yet',
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showAuditHistorySheet(Map<String, dynamic> req) {
    final rawTrail = req['auditTrail'];
    final trail = rawTrail is List
        ? rawTrail
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList()
        : <Map<String, dynamic>>[];

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.55,
          maxChildSize: 0.85,
          minChildSize: 0.35,
          builder: (_, controller) => Padding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.history_rounded, color: Color(0xFF28006D)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Audit History • ${req['requestNumber'] ?? ''}',
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (trail.isEmpty)
                  const Expanded(
                    child: Center(
                      child: Text(
                        'No audit events recorded yet.',
                        style: TextStyle(color: Color(0xFF5D576B)),
                      ),
                    ),
                  )
                else
                  Expanded(
                    child: ListView.separated(
                      controller: controller,
                      itemCount: trail.length,
                      separatorBuilder: (_, _) => const Divider(height: 16),
                      itemBuilder: (_, idx) {
                        final entry = trail[idx];
                        final action =
                            (entry['action']?.toString() ?? 'EVENT')
                                .replaceAll('_', ' ');
                        final role = entry['actorRole']?.toString() ?? 'SYSTEM';
                        final details = entry['details']?.toString() ?? '';
                        final ts = _formatDateTime(entry['timestamp']);
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Text(
                                  action,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF28006D),
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEFF4FF),
                                    borderRadius: BorderRadius.circular(999),
                                  ),
                                  child: Text(
                                    role,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF28006D),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            if (details.isNotEmpty)
                              Text(
                                details,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: Color(0xFF494552),
                                ),
                              ),
                            const SizedBox(height: 2),
                            Text(
                              ts,
                              style: const TextStyle(
                                fontSize: 11,
                                color: Color(0xFF7A7583),
                              ),
                            ),
                          ],
                        );
                      },
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _kvRow(String label, String value, {bool boldValue = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 135,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                color: Color(0xFF6B6577),
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: TextStyle(
                fontSize: 13,
                color: boldValue
                    ? const Color(0xFF28006D)
                    : const Color(0xFF0B1C30),
                fontWeight: boldValue ? FontWeight.w800 : FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTimelineStep({
    required String title,
    required String subtitle,
    required bool completed,
    bool isLast = false,
    Color activeColor = const Color(0xFF28006D),
  }) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Column(
          children: [
            Container(
              width: 18,
              height: 18,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: completed ? activeColor : const Color(0xFFE7ECF6),
              ),
              child: completed
                  ? const Icon(Icons.check, size: 11, color: Colors.white)
                  : null,
            ),
            if (!isLast)
              Container(
                width: 2,
                height: 28,
                color: completed
                    ? activeColor.withValues(alpha: 0.35)
                    : const Color(0xFFE7ECF6),
              ),
          ],
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(bottom: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: completed
                        ? const Color(0xFF0B1C30)
                        : const Color(0xFF7A7583),
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: const TextStyle(
                    fontSize: 11,
                    color: Color(0xFF6B6577),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildList() {
    if (_requests.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: const [
              Icon(Icons.receipt_long_outlined,
                  size: 48, color: Color(0xFF9E98AD)),
              SizedBox(height: 12),
              Text(
                'No incoming cash discount requests.',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
      );
    }
    return RefreshIndicator(
      onRefresh: () => _load(forceRefresh: true),
      child: ListView.builder(
        padding: const EdgeInsets.all(16),
        itemCount: _requests.length,
        itemBuilder: (_, idx) {
          final r = _requests[idx];
          final patientName =
              (r['patient'] as Map?)?['fullName']?.toString() ?? 'Patient';
          final procName =
              (r['procedure'] as Map?)?['name']?.toString() ?? 'Procedure';
          final facName =
              (r['facility'] as Map?)?['name']?.toString() ?? 'Facility';
          final status = r['status']?.toString() ?? '';
          final style = _statusStyle(status);
          final currency = r['currency']?.toString() ?? 'USD';
          final amount = r['finalPayableAmount'] ?? r['referencePrice'];

          return Container(
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE7ECF6)),
              boxShadow: [
                BoxShadow(
                  color: const Color(0xFF28006D).withValues(alpha: 0.04),
                  blurRadius: 10,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: InkWell(
              borderRadius: BorderRadius.circular(16),
              onTap: () => _openDetail(r['id'].toString()),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            r['requestNumber']?.toString() ?? '',
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF28006D),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: style.bg,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            style.label,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: style.fg,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      '$patientName — $procName',
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            facName,
                            style: const TextStyle(
                              fontSize: 12,
                              color: Color(0xFF6B6577),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                        if (amount != null)
                          Text(
                            _formatMoney(amount, currency),
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFF00696B),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildDetail(Map<String, dynamic> req) {
    final status = req['status']?.toString() ?? '';
    final style = _statusStyle(status);
    final patientName =
        (req['patient'] as Map?)?['fullName']?.toString() ?? 'Patient';
    final procName =
        (req['procedure'] as Map?)?['name']?.toString() ?? 'Procedure';
    final facName =
        (req['facility'] as Map?)?['name']?.toString() ?? 'Facility';
    final currency = req['currency']?.toString() ?? 'USD';
    final refPrice = req['referencePrice'] ?? 0;
    final canReview =
        status == 'PENDING_DOCTOR_REVIEW' || status == 'SUBMITTED';

    final discountPct = req['approvedDiscountPercent'] ??
        req['counterOfferDiscountPercent'] ??
        req['requestedDiscountPercent'] ??
        0;
    final discountAmt = req['approvedDiscountAmount'] ??
        req['counterOfferDiscountAmount'] ??
        0;
    final finalPayable = req['finalPayableAmount'] ??
        req['counterOfferFinalAmount'] ??
        refPrice;

    final isReviewed = req['doctorReviewedAt'] != null;
    final isDecisionTerminal = [
      'APPROVED',
      'COUNTER_OFFERED',
      'REJECTED',
      'CANCELLED',
      'EXPIRED',
    ].contains(status);
    final isAccepted = req['patientAcceptedAt'] != null;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [Color(0xFF28006D), Color(0xFF3F1D8B)],
              ),
              borderRadius: BorderRadius.circular(18),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Expanded(
                      child: Text(
                        'Cash Discount Request',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF56F5F8),
                        ),
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: style.bg,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        style.label,
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          color: style.fg,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  req['requestNumber']?.toString() ?? '',
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w800,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  '$patientName • $facName',
                  style: TextStyle(
                    fontSize: 13,
                    color: Colors.white.withValues(alpha: 0.88),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 2. Patient & Procedure Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE7ECF6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Patient & Procedure',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 10),
                _kvRow('Patient Name', patientName),
                _kvRow('Procedure', procName),
                _kvRow('Facility', facName),
                _kvRow('Request Date', _formatDate(req['createdAt'])),
                _kvRow(
                  'Payment Preference',
                  _formatPaymentPreference(req['paymentPreference'], req),
                ),
                if (req['patientNotes'] != null &&
                    req['patientNotes'].toString().trim().isNotEmpty)
                  _kvRow('Patient Notes', req['patientNotes'].toString()),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 3. Financial Summary Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE7ECF6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Financial Summary',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 10),
                _kvRow(
                  'Original Reference Price',
                  _formatMoney(refPrice, currency),
                ),
                _kvRow(
                  status == 'COUNTER_OFFERED'
                      ? 'Counter-Offer Discount'
                      : 'Approved Discount (%)',
                  '${(discountPct is num ? discountPct : num.tryParse(discountPct.toString()) ?? 0).toStringAsFixed(1)}%',
                ),
                _kvRow(
                  'Discount Amount',
                  '- ${_formatMoney(discountAmt, currency)}',
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF4FF),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFD5E1FF)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Final Payable Amount',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF28006D),
                        ),
                      ),
                      Text(
                        _formatMoney(finalPayable, currency),
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF00696B),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // 4. Request Timeline Card
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE7ECF6)),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Request Timeline',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 12),
                _buildTimelineStep(
                  title: 'Request Submitted',
                  subtitle: _formatDateTime(req['createdAt']),
                  completed: true,
                ),
                _buildTimelineStep(
                  title: 'Doctor Reviewed',
                  subtitle: isReviewed
                      ? _formatDateTime(req['doctorReviewedAt'])
                      : 'Awaiting doctor review',
                  completed: isReviewed,
                ),
                _buildTimelineStep(
                  title: status == 'REJECTED'
                      ? 'Rejected'
                      : (status == 'COUNTER_OFFERED'
                          ? 'Counter-Offered'
                          : 'Approved'),
                  subtitle: isDecisionTerminal
                      ? _formatDateTime(
                          req['supervisorReviewedAt'] ??
                              req['doctorReviewedAt'] ??
                              req['updatedAt'],
                        )
                      : 'Pending decision',
                  completed: isDecisionTerminal,
                  activeColor: status == 'REJECTED'
                      ? const Color(0xFFBA1A1A)
                      : const Color(0xFF00696B),
                  isLast: !isAccepted,
                ),
                if (isAccepted)
                  _buildTimelineStep(
                    title: 'Patient Accepted Terms',
                    subtitle: _formatDateTime(req['patientAcceptedAt']),
                    completed: true,
                    activeColor: const Color(0xFF00696B),
                    isLast: true,
                  ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // 5. Doctor Actions
          if (canReview)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: const Color(0xFFE7ECF6)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Doctor Review Actions',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF28006D),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _discountController,
                    keyboardType:
                        const TextInputType.numberWithOptions(decimal: true),
                    decoration: const InputDecoration(
                      labelText: 'Discount Percentage (%)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _notesController,
                    decoration: const InputDecoration(
                      labelText: 'Doctor / Counter-Offer Notes',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: _rejectReasonController,
                    decoration: const InputDecoration(
                      labelText: 'Rejection Reason (if declining)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      onPressed: _submitting ? null : _approve,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('Approve Discount'),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _submitting ? null : _counterOffer,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF00696B),
                            side: const BorderSide(color: Color(0xFF00696B)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Propose Counter Offer'),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: _submitting ? null : _reject,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFBA1A1A),
                            side: const BorderSide(color: Color(0xFFBA1A1A)),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text('Reject Request'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            )
          else
            Row(
              children: [
                Expanded(
                  child: ElevatedButton.icon(
                    onPressed: () => _showDecisionSheet(req),
                    icon: const Icon(Icons.verified_outlined, size: 18),
                    label: const Text('View Decision'),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF28006D),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: OutlinedButton.icon(
                    onPressed: () => _showAuditHistorySheet(req),
                    icon: const Icon(Icons.history_rounded, size: 18),
                    label: const Text('View Audit History'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: const Color(0xFF28006D),
                      side: const BorderSide(color: Color(0xFF28006D)),
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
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
}
