import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/cash_discount_service.dart';

class CashDiscountOptionsPage extends StatefulWidget {
  const CashDiscountOptionsPage({super.key});

  @override
  State<CashDiscountOptionsPage> createState() =>
      _CashDiscountOptionsPageState();
}

class _CashDiscountOptionsPageState extends State<CashDiscountOptionsPage> {
  final CashDiscountService _service = CashDiscountService.instance;
  final TextEditingController _facilitySearchController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();

  int _tabIndex = 0; // 0 = New Request Wizard, 1 = Request History
  int _step = 0; // 0..4
  bool _initializedFromArgs = false;

  bool _isLoading = false;
  bool _isSubmitting = false;
  bool _isPdfBusy = false;
  String? _error;
  String? _pdfError;

  // Step 1
  List<Map<String, dynamic>> _facilities = const [];
  String? _selectedFacilityType;
  Map<String, dynamic>? _selectedFacility;

  // Step 2
  List<Map<String, dynamic>> _procedures = const [];
  Map<String, dynamic>? _selectedProcedure;

  // Step 3
  List<Map<String, dynamic>> _doctors = const [];
  Map<String, dynamic>? _selectedDoctor;

  // Step 4
  String _paymentPreference = 'FULL_PAYMENT'; // FULL_PAYMENT | FINANCING
  List<Map<String, dynamic>> _financingPlans = const [];
  Map<String, dynamic>? _selectedFinancingPlan;

  // History & Detail
  List<Map<String, dynamic>> _requests = const [];
  Map<String, dynamic>? _activeRequest;
  String? _pendingIdempotencyKey;

  String _formatFacilityType(String? raw) {
    switch ((raw ?? '').trim().toUpperCase()) {
      case 'HOSPITAL':
        return 'Hospital';
      case 'CLINIC':
        return 'Clinic';
      case 'SPECIALTY_CENTER':
        return 'Specialty Center';
      default:
        final cleaned = (raw ?? '').trim().replaceAll('_', ' ');
        if (cleaned.isEmpty) return 'Facility';
        return cleaned
            .split(RegExp(r'\s+'))
            .map((w) => w.isEmpty ? '' : '${w[0].toUpperCase()}${w.substring(1).toLowerCase()}')
            .join(' ');
    }
  }

  @override
  void initState() {
    super.initState();
    _loadFacilities();
    _loadRequests();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromArgs) {
      _initializedFromArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map && args['requestId'] != null) {
        _openRequestDetail(args['requestId'].toString());
      }
    }
  }

  @override
  void dispose() {
    _facilitySearchController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  Future<void> _loadFacilities() async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _service.getEligibleFacilities(
      q: _facilitySearchController.text,
      facilityType: _selectedFacilityType,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.isSuccess && res.data != null) {
        _facilities = res.data!;
      } else {
        _error = res.errorMessage;
      }
    });
  }

  Future<void> _loadProcedures(String facilityId) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _service.getFacilityProcedures(facilityId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.isSuccess && res.data != null) {
        _procedures = res.data!;
      } else {
        _error = res.errorMessage;
      }
    });
  }

  Future<void> _loadDoctors(String facilityId) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _service.getFacilityDoctors(facilityId);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.isSuccess && res.data != null) {
        _doctors = res.data!;
      } else {
        _error = res.errorMessage;
      }
    });
  }

  Future<void> _loadFinancingPlans(String facilityId, double? price) async {
    setState(() {
      _isLoading = true;
      _error = null;
    });
    final res = await _service.getFacilityFinancingPlans(
      facilityId,
      referencePrice: price,
    );
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.isSuccess && res.data != null) {
        _financingPlans = res.data!;
      } else {
        _error = res.errorMessage;
      }
    });
  }

  Future<void> _loadRequests() async {
    final res = await _service.getMyRequests();
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() => _requests = res.data!);
    }
  }

  Future<void> _openRequestDetail(String id) async {
    setState(() {
      _isLoading = true;
      _error = null;
      _tabIndex = 1;
    });
    final res = await _service.getRequestById(id);
    if (!mounted) return;
    setState(() {
      _isLoading = false;
      if (res.isSuccess && res.data != null) {
        _activeRequest = res.data;
      } else {
        _error = res.errorMessage;
      }
    });
  }

  Future<void> _confirmAndSubmit() async {
    if (_selectedFacility == null ||
        _selectedProcedure == null ||
        _selectedDoctor == null) {
      return;
    }
    if (_paymentPreference == 'FINANCING' && _selectedFinancingPlan == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select an eligible financing plan.')),
      );
      return;
    }

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(
          'Send Request to Doctor?',
          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
        ),
        content: Text(
          'Your request will be sent to ${_selectedDoctor!['fullName']} at ${_selectedFacility!['name']} for review. No payment will be collected now.',
          style: GoogleFonts.plusJakartaSans(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          ElevatedButton(
            onPressed: () => Navigator.pop(ctx, true),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              foregroundColor: Colors.white,
            ),
            child: const Text('Confirm & Send'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    _pendingIdempotencyKey ??=
        'cdr-${DateTime.now().microsecondsSinceEpoch}-${_selectedFacility!['id']}-${_selectedProcedure!['procedureId']}';

    setState(() {
      _isSubmitting = true;
      _error = null;
    });

    final res = await _service.submitRequest(
      facilityId: _selectedFacility!['id'].toString(),
      procedureId: _selectedProcedure!['procedureId'].toString(),
      doctorProfileId: _selectedDoctor!['doctorProfileId'].toString(),
      paymentPreference: _paymentPreference,
      financingPackageId: _paymentPreference == 'FINANCING'
          ? _selectedFinancingPlan!['id'].toString()
          : null,
      patientNotes: _notesController.text,
      idempotencyKey: _pendingIdempotencyKey!,
    );

    if (!mounted) return;
    setState(() => _isSubmitting = false);

    if (res.isSuccess && res.data != null) {
      _pendingIdempotencyKey = null;
      await _loadRequests();
      setState(() {
        _activeRequest = res.data;
        _tabIndex = 1;
        _step = 0;
      });
    } else {
      setState(() => _error = res.errorMessage);
    }
  }

  Future<void> _acceptTerms(String id) async {
    setState(() => _isSubmitting = true);
    final res = await _service.acceptFinalTerms(id);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (res.isSuccess && res.data != null) {
      setState(() => _activeRequest = res.data);
      await _loadRequests();
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Final discount terms accepted.')),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.errorMessage ?? 'Failed to accept terms')),
      );
    }
  }

  Future<Uint8List?> _fetchApprovalPdfBytes(String requestId) async {
    setState(() {
      _isPdfBusy = true;
      _pdfError = null;
    });
    final res = await _service.downloadApprovalPdf(requestId);
    if (!mounted) return null;
    setState(() => _isPdfBusy = false);
    if (!res.isSuccess || res.data == null) {
      setState(() {
        _pdfError = res.errorMessage ??
            'Unable to fetch approval PDF. Check connection and retry.';
      });
      return null;
    }
    return res.data;
  }

  Future<void> _viewApprovalPdf(Map<String, dynamic> req) async {
    final id = req['id']?.toString() ?? '';
    final reqNo = req['requestNumber']?.toString() ?? 'approval';
    final bytes = await _fetchApprovalPdfBytes(id);
    if (bytes == null || !mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (ctx) => Scaffold(
          backgroundColor: const Color(0xFFF4F6FA),
          appBar: AppBar(
            title: Text(
              'Approval PDF • $reqNo',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w700,
              ),
            ),
            backgroundColor: Colors.white,
            foregroundColor: const Color(0xFF28006D),
            elevation: 0.5,
            actions: [
              IconButton(
                tooltip: 'Print PDF',
                icon: const Icon(Icons.print_outlined),
                onPressed: () async {
                  await Printing.layoutPdf(
                    onLayout: (_) async => bytes,
                    name: '$reqNo-approval.pdf',
                  );
                },
              ),
              IconButton(
                tooltip: 'Download PDF',
                icon: const Icon(Icons.download_outlined),
                onPressed: () => _downloadApprovalPdf(req),
              ),
              IconButton(
                tooltip: 'Share PDF',
                icon: const Icon(Icons.share_outlined),
                onPressed: () => _shareApprovalPdf(req),
              ),
            ],
          ),
          body: PdfPreview(
            build: (_) async => bytes,
            pdfFileName: '$reqNo-approval.pdf',
            useActions: false,
            canChangeOrientation: false,
            canChangePageFormat: false,
            canDebug: false,
            allowPrinting: false,
            allowSharing: false,
            scrollViewDecoration: const BoxDecoration(
              color: Color(0xFFF4F6FA),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _downloadApprovalPdf(Map<String, dynamic> req) async {
    final id = req['id']?.toString() ?? '';
    final reqNo = req['requestNumber']?.toString() ?? 'approval';
    final bytes = await _fetchApprovalPdfBytes(id);
    if (bytes == null || !mounted) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final file = File('${dir.path}/$reqNo-approval.pdf');
      await file.writeAsBytes(bytes, flush: true);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Saved $reqNo-approval.pdf'),
          backgroundColor: const Color(0xFF00696B),
          action: SnackBarAction(
            label: 'Open',
            textColor: Colors.white,
            onPressed: () => OpenFilex.open(file.path),
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _pdfError = 'Failed to save PDF: $e');
    }
  }

  Future<void> _shareApprovalPdf(Map<String, dynamic> req) async {
    final id = req['id']?.toString() ?? '';
    final reqNo = req['requestNumber']?.toString() ?? 'approval';
    final bytes = await _fetchApprovalPdfBytes(id);
    if (bytes == null || !mounted) return;
    try {
      final dir = await getTemporaryDirectory();
      final file = File('${dir.path}/$reqNo-approval.pdf');
      await file.writeAsBytes(bytes, flush: true);
      await Share.shareXFiles(
        [XFile(file.path)],
        text: 'CareID Cash Discount Approval Document ($reqNo)',
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _pdfError = 'Failed to share PDF: $e');
    }
  }

  Future<void> _cancelRequest(String id) async {
    setState(() => _isSubmitting = true);
    final res = await _service.cancelRequest(id);
    if (!mounted) return;
    setState(() => _isSubmitting = false);
    if (res.isSuccess && res.data != null) {
      setState(() => _activeRequest = res.data);
      await _loadRequests();
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(res.errorMessage ?? 'Failed to cancel request')),
      );
    }
  }

  String _formatMoney(dynamic val, [String currency = 'USD']) {
    if (val == null) return 'Pending';
    final numVal = val is num ? val.toDouble() : double.tryParse(val.toString());
    if (numVal == null) return 'Pending';
    final sym = currency == 'INR' ? '₹' : '\$';
    return '$sym${NumberFormat('#,##0.00').format(numVal)}';
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            _buildHeader(context),
            _buildTopTabs(),
            Expanded(
              child: _tabIndex == 0
                  ? _buildWizardBody()
                  : _buildHistoryOrDetailBody(),
            ),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
    );
  }

  Widget _buildHeader(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
      color: const Color(0xFFF8F9FF),
      child: Row(
        children: [
          GestureDetector(
            onTap: () {
              if (_tabIndex == 1 && _activeRequest != null) {
                setState(() => _activeRequest = null);
              } else if (_tabIndex == 0 && _step > 0) {
                setState(() => _step -= 1);
              } else {
                Navigator.of(context).pop();
              }
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: const Icon(Icons.arrow_back, size: 18, color: Color(0xFF0B1C30)),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Cash Discount Requests',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                Text(
                  'Facility-verified pricing & doctor review',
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
    );
  }

  Widget _buildTopTabs() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: _tabButton(
              label: 'New Request',
              selected: _tabIndex == 0,
              onTap: () => setState(() {
                _tabIndex = 0;
                _activeRequest = null;
              }),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _tabButton(
              label: 'My Requests (${_requests.length})',
              selected: _tabIndex == 1,
              onTap: () {
                _loadRequests();
                setState(() {
                  _tabIndex = 1;
                  _activeRequest = null;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _tabButton({
    required String label,
    required bool selected,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10),
        decoration: BoxDecoration(
          color: selected ? const Color(0xFF28006D) : Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: selected ? const Color(0xFF28006D) : const Color(0xFFCBC4D4),
          ),
        ),
        child: Center(
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: selected ? Colors.white : const Color(0xFF0B1C30),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildWizardBody() {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildStepIndicator(),
          const SizedBox(height: 16),
          if (_error != null) ...[
            _buildErrorBanner(_error!),
            const SizedBox(height: 12),
          ],
          if (_isLoading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 40),
              child: Center(
                child: CircularProgressIndicator(color: Color(0xFF28006D)),
              ),
            )
          else if (_step == 0)
            _buildStep1Facility()
          else if (_step == 1)
            _buildStep2Procedure()
          else if (_step == 2)
            _buildStep3Doctor()
          else if (_step == 3)
            _buildStep4Payment()
          else
            _buildStep5Review(),
        ],
      ),
    );
  }

  Widget _buildStepIndicator() {
    const labels = ['Facility', 'Procedure', 'Doctor', 'Payment', 'Review'];
    return Row(
      children: List.generate(labels.length, (i) {
        final active = i == _step;
        final done = i < _step;
        return Expanded(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 3),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Container(
                  width: double.infinity,
                  height: 6,
                  decoration: BoxDecoration(
                    color: done
                        ? const Color(0xFF00696B)
                        : (active
                            ? const Color(0xFF28006D)
                            : const Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  labels[i],
                  maxLines: 1,
                  softWrap: false,
                  textAlign: TextAlign.center,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: active || done ? FontWeight.w700 : FontWeight.w500,
                    color: active
                        ? const Color(0xFF28006D)
                        : const Color(0xFF64748B),
                  ),
                ),
              ],
            ),
          ),
        );
      }),
    );
  }

  Widget _buildErrorBanner(String msg) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF5F5),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFFECACA)),
      ),
      child: Text(
        msg,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 12,
          color: const Color(0xFF991B1B),
        ),
      ),
    );
  }

  // ─── Step 1: Select Facility ─────────────────────────────────────────────

  Widget _buildStep1Facility() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Facility',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Choose a CareID-verified facility to view configured procedures and participating doctors.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _facilitySearchController,
          onSubmitted: (_) => _loadFacilities(),
          decoration: InputDecoration(
            hintText: 'Search facility name or city',
            prefixIcon: const Icon(Icons.search, size: 18),
            suffixIcon: IconButton(
              icon: const Icon(Icons.arrow_forward, size: 18),
              onPressed: _loadFacilities,
            ),
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
              borderSide: const BorderSide(color: Color(0xFFCBC4D4)),
            ),
          ),
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          children: [null, 'HOSPITAL', 'CLINIC', 'SPECIALTY_CENTER'].map((ft) {
            final selected = _selectedFacilityType == ft;
            return ChoiceChip(
              label: Text(ft == null ? 'All Types' : _formatFacilityType(ft)),
              selected: selected,
              onSelected: (_) {
                setState(() => _selectedFacilityType = ft);
                _loadFacilities();
              },
            );
          }).toList(),
        ),
        const SizedBox(height: 12),
        if (_facilities.isEmpty)
          _emptyBox(
            'No Verified Facilities Available',
            'No verified facilities matched your current filter.',
          )
        else
          ..._facilities.map((fac) {
            final categories = (fac['availableCategories'] as List?)
                    ?.map((e) => e.toString())
                    .toList() ??
                const <String>[];
            final selected = _selectedFacility?['id'] == fac['id'];
            return GestureDetector(
              onTap: () async {
                setState(() {
                  _selectedFacility = fac;
                  _selectedProcedure = null;
                  _selectedDoctor = null;
                  _selectedFinancingPlan = null;
                  _step = 1;
                });
                await _loadProcedures(fac['id'].toString());
              },
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: selected
                        ? const Color(0xFF28006D)
                        : const Color(0xFFCBC4D4),
                    width: selected ? 2 : 1,
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            fac['name']?.toString() ?? 'Facility',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFE6FFFA),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            fac['verificationStatus']?.toString() ?? 'VERIFIED',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF00696B),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${_formatFacilityType(fac['facilityType']?.toString() ?? 'HOSPITAL')} • ${fac['city'] ?? ''}, ${fac['state'] ?? ''}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    if (categories.isNotEmpty) ...[
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: categories
                            .take(4)
                            .map(
                              (c) => Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFEFF4FF),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Text(
                                  c,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF28006D),
                                  ),
                                ),
                              ),
                            )
                            .toList(),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ─── Step 2: Select Procedure ────────────────────────────────────────────

  Widget _buildStep2Procedure() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Select Treatment / Procedure',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Configured procedures at ${_selectedFacility?['name'] ?? 'selected facility'}.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 12),
        if (_procedures.isEmpty)
          _emptyBox(
            'No Configured Procedures',
            'This facility currently has no active procedures configured in its catalog.',
          )
        else
          ..._procedures.map((proc) {
            final currency = proc['currency']?.toString() ?? 'USD';
            return GestureDetector(
              onTap: () async {
                setState(() {
                  _selectedProcedure = proc;
                  _selectedDoctor = null;
                  _selectedFinancingPlan = null;
                  _step = 2;
                });
                await _loadDoctors(_selectedFacility!['id'].toString());
              },
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBC4D4)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            proc['name']?.toString() ?? 'Procedure',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                        Text(
                          _formatMoney(proc['referencePrice'], currency),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '${proc['category'] ?? ''} • Code: ${proc['code'] ?? ''}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    if ((proc['description']?.toString() ?? '').isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        proc['description'].toString(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ─── Step 3: Choose Doctor ───────────────────────────────────────────────

  Widget _buildStep3Doctor() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Choose Your Doctor',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 4),
        Text(
          'Verified doctors actively associated with ${_selectedFacility?['name'] ?? 'this facility'}.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF494552),
          ),
        ),
        const SizedBox(height: 12),
        if (_doctors.isEmpty)
          _emptyBox(
            'No Eligible Doctors Found',
            'No verified doctors are currently associated with this facility.',
          )
        else
          ..._doctors.map((doc) {
            return GestureDetector(
              onTap: () async {
                setState(() {
                  _selectedDoctor = doc;
                  _step = 3;
                });
                final price = (_selectedProcedure?['referencePrice'] as num?)
                    ?.toDouble();
                await _loadFinancingPlans(
                  _selectedFacility!['id'].toString(),
                  price,
                );
              },
              child: Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 12),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFCBC4D4)),
                ),
                child: Row(
                  children: [
                    Container(
                      width: 46,
                      height: 46,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.medical_services_outlined,
                        color: Color(0xFF28006D),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            doc['fullName']?.toString() ?? 'Doctor',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            '${doc['primarySpecialization'] ?? 'Specialist'} • ${doc['facilityName'] ?? ''}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_right, color: Color(0xFF28006D)),
                  ],
                ),
              ),
            );
          }),
      ],
    );
  }

  // ─── Step 4: Choose Payment Option ───────────────────────────────────────

  Widget _buildStep4Payment() {
    final currency = _selectedProcedure?['currency']?.toString() ?? 'USD';
    final refPrice = _formatMoney(_selectedProcedure?['referencePrice'], currency);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'How Would You Like to Pay?',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 12),
        // Option B — Full Payment / Cash Discount Request
        GestureDetector(
          onTap: () => setState(() {
            _paymentPreference = 'FULL_PAYMENT';
            _selectedFinancingPlan = null;
          }),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _paymentPreference == 'FULL_PAYMENT'
                    ? const Color(0xFF28006D)
                    : const Color(0xFFCBC4D4),
                width: _paymentPreference == 'FULL_PAYMENT' ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Pay in Full / Cash Discount Request',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                _kv('Procedure Reference Price', refPrice),
                _kv('Discount Status', 'Awaiting Doctor Review'),
                _kv('Final Amount', 'Pending Doctor Confirmation'),
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        // Option A — Financing
        GestureDetector(
          onTap: () => setState(() => _paymentPreference = 'FINANCING'),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: _paymentPreference == 'FINANCING'
                    ? const Color(0xFF28006D)
                    : const Color(0xFFCBC4D4),
                width: _paymentPreference == 'FINANCING' ? 2 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Financing Preference',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Selecting a plan indicates preference only and does not constitute partner approval.',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: const Color(0xFF494552),
                  ),
                ),
                if (_paymentPreference == 'FINANCING') ...[
                  const SizedBox(height: 12),
                  if (_financingPlans.isEmpty)
                    Text(
                      'No active financing plans are configured for this facility.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF991B1B),
                      ),
                    )
                  else
                    ..._financingPlans.map((plan) {
                      final isChosen = _selectedFinancingPlan?['id'] == plan['id'];
                      final est = plan['estimatedMonthlyPayment'];
                      return GestureDetector(
                        onTap: () => setState(() => _selectedFinancingPlan = plan),
                        child: Container(
                          width: double.infinity,
                          margin: const EdgeInsets.only(bottom: 8),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: isChosen
                                ? const Color(0xFFEFF4FF)
                                : const Color(0xFFF8F9FF),
                            borderRadius: BorderRadius.circular(12),
                            border: Border.all(
                              color: isChosen
                                  ? const Color(0xFF28006D)
                                  : const Color(0xFFE2E8F0),
                            ),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${plan['provider']} — ${plan['name']}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0B1C30),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'APR: ${plan['apr']}% • Terms: ${(plan['tenureMonths'] as List).join('/')} mo • Fee: ${_formatMoney(plan['processingFee'], currency)}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                              if (est != null)
                                Text(
                                  'Est. ${_formatMoney(est, currency)}/mo (${plan['defaultTenureMonths']} mo)',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: const Color(0xFF00696B),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      );
                    }),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 48,
          child: ElevatedButton(
            onPressed: (_paymentPreference == 'FINANCING' &&
                    _selectedFinancingPlan == null)
                ? null
                : () => setState(() => _step = 4),
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: const Text('Continue to Review'),
          ),
        ),
      ],
    );
  }

  // ─── Step 5: Review & Submit ─────────────────────────────────────────────

  Widget _buildStep5Review() {
    final currency = _selectedProcedure?['currency']?.toString() ?? 'USD';
    final patientName = DemoPatientProfileStore.instance.fullName.isNotEmpty
        ? DemoPatientProfileStore.instance.fullName
        : 'Authenticated Patient';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'Review & Submit Request',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 20,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0B1C30),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFCBC4D4)),
          ),
          child: Column(
            children: [
              _kv('Patient', patientName),
              _kv('Facility', _selectedFacility?['name']?.toString() ?? ''),
              _kv('Procedure', _selectedProcedure?['name']?.toString() ?? ''),
              _kv('Doctor', _selectedDoctor?['fullName']?.toString() ?? ''),
              _kv(
                'Payment Preference',
                _paymentPreference == 'FINANCING'
                    ? 'Financing (${_selectedFinancingPlan?['name'] ?? ''})'
                    : 'Pay in Full',
              ),
              _kv(
                'Reference Price',
                _formatMoney(_selectedProcedure?['referencePrice'], currency),
              ),
              _kv('Discount', 'Pending Review'),
              _kv('Final Amount', 'Pending Confirmation'),
            ],
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _notesController,
          maxLines: 3,
          decoration: InputDecoration(
            labelText: 'Optional note for doctor',
            filled: true,
            fillColor: Colors.white,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
        ),
        const SizedBox(height: 18),
        SizedBox(
          width: double.infinity,
          height: 50,
          child: ElevatedButton(
            onPressed: _isSubmitting ? null : _confirmAndSubmit,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: _isSubmitting
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Text('Send Request to Doctor'),
          ),
        ),
      ],
    );
  }

  // ─── History & Detail Views (Part F) ─────────────────────────────────────

  Widget _buildHistoryOrDetailBody() {
    if (_isLoading) {
      return const Center(
        child: CircularProgressIndicator(color: Color(0xFF28006D)),
      );
    }
    if (_activeRequest != null) {
      return _buildRequestDetail(_activeRequest!);
    }

    return RefreshIndicator(
      onRefresh: _loadRequests,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
        children: [
          if (_requests.isEmpty)
            _emptyBox(
              'No Cash Discount Requests Yet',
              'Submit a request from the New Request tab to request a doctor-reviewed discount.',
            )
          else
            ..._requests.map((r) {
              final status = r['status']?.toString() ?? 'PENDING_DOCTOR_REVIEW';
              final proc = (r['procedure'] as Map?)?['name'] ?? 'Procedure';
              final fac = (r['facility'] as Map?)?['name'] ?? 'Facility';
              final doc = (r['doctor'] as Map?)?['fullName'] ?? 'Doctor';
              return GestureDetector(
                onTap: () => setState(() => _activeRequest = r),
                child: Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(16),
                    border: Border.all(color: const Color(0xFFCBC4D4)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text(
                            r['requestNumber']?.toString() ?? '',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF28006D),
                            ),
                          ),
                          _statusBadge(status),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        proc.toString(),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      Text(
                        '$doc • $fac',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }),
        ],
      ),
    );
  }

  Widget _buildRequestDetail(Map<String, dynamic> req) {
    final status = req['status']?.toString() ?? 'PENDING_DOCTOR_REVIEW';
    final currency = req['currency']?.toString() ?? 'USD';
    final docName = (req['doctor'] as Map?)?['fullName']?.toString() ?? '';
    final facName = (req['facility'] as Map?)?['name']?.toString() ?? '';
    final procName = (req['procedure'] as Map?)?['name']?.toString() ?? '';
    final acceptedAt = req['patientAcceptedAt'];

    String headline;
    if (status == 'APPROVED') {
      headline = 'Your Cash Discount Request Was Approved';
    } else if (status == 'REJECTED') {
      headline = 'Your Cash Discount Request Was Declined';
    } else if (status == 'COUNTER_OFFERED') {
      headline = 'Doctor Proposed Revised Discount Terms';
    } else {
      headline = 'Awaiting Doctor Review';
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 100),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _statusBadge(status),
          const SizedBox(height: 8),
          Text(
            headline,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBC4D4)),
            ),
            child: Column(
              children: [
                _kv('Request ID', req['requestNumber']?.toString() ?? ''),
                _kv('Doctor', docName),
                _kv('Facility', facName),
                _kv('Procedure', procName),
                _kv(
                  'Original Reference Price',
                  _formatMoney(req['referencePrice'], currency),
                ),
                _kv(
                  'Payment Preference',
                  req['paymentPreference'] == 'FINANCING'
                      ? 'Financing (Partner Approval Separate)'
                      : 'Pay in Full',
                ),
                if (status == 'APPROVED') ...[
                  _kv(
                    'Approved Discount',
                    '${req['approvedDiscountPercent'] ?? 0}% (${_formatMoney(req['approvedDiscountAmount'], currency)})',
                  ),
                  _kv(
                    'Final Payable Amount',
                    _formatMoney(req['finalPayableAmount'], currency),
                  ),
                ],
                if (status == 'COUNTER_OFFERED') ...[
                  _kv(
                    'Counter-Offer Discount',
                    '${req['counterOfferDiscountPercent'] ?? 0}% (${_formatMoney(req['counterOfferDiscountAmount'], currency)})',
                  ),
                  _kv(
                    'Proposed Final Amount',
                    _formatMoney(req['counterOfferFinalAmount'], currency),
                  ),
                  if ((req['counterOfferNotes']?.toString() ?? '').isNotEmpty)
                    _kv('Doctor Note', req['counterOfferNotes'].toString()),
                ],
                if (status == 'REJECTED')
                  _kv(
                    'Rejection Reason',
                    req['rejectionReason']?.toString() ?? 'Not specified',
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          if ((status == 'APPROVED' && acceptedAt == null) ||
              status == 'COUNTER_OFFERED')
            SizedBox(
              width: double.infinity,
              height: 48,
              child: ElevatedButton(
                onPressed: _isSubmitting
                    ? null
                    : () => _acceptTerms(req['id'].toString()),
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF00696B),
                  foregroundColor: Colors.white,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: Text(
                  status == 'COUNTER_OFFERED'
                      ? 'Accept Counter Offer'
                      : 'Accept Final Terms',
                ),
              ),
            ),
          if (status == 'APPROVED' && acceptedAt != null)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFE6FFFA),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Final terms accepted on ${acceptedAt.toString().split('T').first}. Payment and scheduling remain separate.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF00696B),
                ),
              ),
            ),
          if (status == 'APPROVED') ...[
            const SizedBox(height: 12),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFD8D0E8)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.picture_as_pdf_rounded,
                        color: Color(0xFF28006D),
                        size: 20,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Approval Document (PDF)',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: acceptedAt == null
                              ? const Color(0xFFFFF4E5)
                              : const Color(0xFFE6FFFA),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          acceptedAt == null
                              ? 'Pending Your Acceptance'
                              : 'Terms Accepted',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            color: acceptedAt == null
                                ? const Color(0xFFB45309)
                                : const Color(0xFF00696B),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Payment Status: Pending. Doctor approval is not payment confirmation, financing approval, clinical clearance, or appointment confirmation.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11,
                      color: const Color(0xFF5D576B),
                    ),
                  ),
                  if (_pdfError != null) ...[
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            _pdfError!,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFFBA1A1A),
                            ),
                          ),
                        ),
                        TextButton(
                          onPressed: _isPdfBusy
                              ? null
                              : () => _viewApprovalPdf(req),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (_isPdfBusy)
                    const Center(
                      child: Padding(
                        padding: EdgeInsets.symmetric(vertical: 8),
                        child: SizedBox(
                          height: 24,
                          width: 24,
                          child: CircularProgressIndicator(strokeWidth: 2.5),
                        ),
                      ),
                    )
                  else
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        ElevatedButton.icon(
                          onPressed: () => _viewApprovalPdf(req),
                          icon: const Icon(Icons.visibility_outlined, size: 16),
                          label: const Text('View PDF'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF28006D),
                            foregroundColor: Colors.white,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _downloadApprovalPdf(req),
                          icon: const Icon(Icons.download_outlined, size: 16),
                          label: const Text('Download PDF'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF28006D),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                        OutlinedButton.icon(
                          onPressed: () => _shareApprovalPdf(req),
                          icon: const Icon(Icons.share_outlined, size: 16),
                          label: const Text('Share PDF'),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF00696B),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ],
          if ([
            'PENDING_DOCTOR_REVIEW',
            'PENDING_SUPERVISOR_APPROVAL',
            'COUNTER_OFFERED',
          ].contains(status)) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              height: 44,
              child: OutlinedButton(
                onPressed: _isSubmitting
                    ? null
                    : () => _cancelRequest(req['id'].toString()),
                child: const Text('Cancel Request'),
              ),
            ),
          ],
          if (status == 'REJECTED') ...[
            SizedBox(
              width: double.infinity,
              height: 46,
              child: ElevatedButton(
                onPressed: () {
                  setState(() {
                    _activeRequest = null;
                    _tabIndex = 0;
                    _step = 2;
                  });
                },
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF28006D),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Choose Another Doctor'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: OutlinedButton(
                onPressed: () {
                  setState(() {
                    _activeRequest = null;
                    _tabIndex = 0;
                    _step = 0;
                  });
                },
                child: const Text('Choose Another Facility'),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              width: double.infinity,
              height: 46,
              child: TextButton(
                onPressed: () => setState(() => _activeRequest = null),
                child: const Text('Return to Cash Discounts'),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _statusBadge(String status) {
    Color bg = const Color(0xFFEFF4FF);
    Color fg = const Color(0xFF28006D);
    if (status == 'APPROVED') {
      bg = const Color(0xFFE6FFFA);
      fg = const Color(0xFF00696B);
    } else if (status == 'REJECTED' || status == 'CANCELLED') {
      bg = const Color(0xFFFFF5F5);
      fg = const Color(0xFFB42318);
    } else if (status == 'COUNTER_OFFERED') {
      bg = const Color(0xFFFFFBEB);
      fg = const Color(0xFFB45309);
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        status.replaceAll('_', ' '),
        style: GoogleFonts.plusJakartaSans(
          fontSize: 10,
          fontWeight: FontWeight.w800,
          color: fg,
        ),
      ),
    );
  }

  Widget _kv(String k, String v) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              k,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              v,
              textAlign: TextAlign.right,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _emptyBox(String title, String subtitle) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      child: Column(
        children: [
          const Icon(Icons.info_outline, size: 32, color: Color(0xFF28006D)),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }
}
