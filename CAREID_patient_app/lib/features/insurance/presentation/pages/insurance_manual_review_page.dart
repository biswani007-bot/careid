import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/routing/app_routes.dart';
import '../../data/mock_insurance_repository.dart';

/// Screen: Dedicated Insurance OCR Review & Manual Edit Screen
class InsuranceManualReviewPage extends StatefulWidget {
  final Map<String, dynamic>? initialData;
  final String? attachedDocumentName;
  final String? attachedDocumentUrl;
  final String? attachmentId;
  final List<int>? fileBytes;
  final String? policyId;
  final bool isEditMode;
  final bool fromOnboarding;

  const InsuranceManualReviewPage({
    super.key,
    this.initialData,
    this.attachedDocumentName,
    this.attachedDocumentUrl,
    this.attachmentId,
    this.fileBytes,
    this.policyId,
    this.isEditMode = false,
    this.fromOnboarding = false,
  });

  @override
  State<InsuranceManualReviewPage> createState() => _InsuranceManualReviewPageState();
}

class _InsuranceManualReviewPageState extends State<InsuranceManualReviewPage> {
  final _formKey = GlobalKey<FormState>();

  late TextEditingController _providerCtrl;
  late TextEditingController _policyNumberCtrl;
  late TextEditingController _groupNumberCtrl;
  late TextEditingController _memberNameCtrl;
  late TextEditingController _expiryDateCtrl;
  late TextEditingController _notesCtrl;

  String _selectedInsuranceType = 'Health';
  final List<String> _insuranceTypes = ['Health', 'Dental', 'Vision', 'Other'];
  bool _isPrimary = false;
  bool _isSubmitting = false;

  DateTime? _selectedExpiryDate;

  @override
  void initState() {
    super.initState();
    final init = widget.initialData;
    _providerCtrl = TextEditingController(text: init?['providerName']?.toString() ?? '');
    _policyNumberCtrl = TextEditingController(text: init?['policyNumber']?.toString() ?? '');
    _groupNumberCtrl = TextEditingController(text: init?['groupNumber']?.toString() ?? '');
    _memberNameCtrl = TextEditingController(text: init?['memberName']?.toString() ?? '');
    _expiryDateCtrl = TextEditingController(text: init?['validUpTo']?.toString() ?? init?['expiryDate']?.toString() ?? '');
    _notesCtrl = TextEditingController(text: init?['coverageDetails']?.toString() ?? '');

    if (init?['insuranceType'] != null) {
      final type = init!['insuranceType'].toString();
      final match = _insuranceTypes.firstWhere(
        (t) => t.toLowerCase() == type.toLowerCase(),
        orElse: () => 'Health',
      );
      _selectedInsuranceType = match;
    }
    _isPrimary = init?['isPrimary'] == true;

    if (widget.fileBytes != null && widget.fileBytes!.isNotEmpty) {
      final key = widget.attachedDocumentName ?? 'insurance_scanned_card.png';
      MockInsuranceRepository.instance.cacheDocumentBytes(key, Uint8List.fromList(widget.fileBytes!));
    }
  }

  @override
  void dispose() {
    _providerCtrl.dispose();
    _policyNumberCtrl.dispose();
    _groupNumberCtrl.dispose();
    _memberNameCtrl.dispose();
    _expiryDateCtrl.dispose();
    _notesCtrl.dispose();
    super.dispose();
  }

  Future<void> _selectExpiryDate() async {
    final now = DateTime.now();
    final initial = _selectedExpiryDate ?? now.add(const Duration(days: 365));
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isBefore(now) ? now : initial,
      firstDate: DateTime(now.year - 5),
      lastDate: DateTime(now.year + 20),
      builder: (context, child) {
        return Theme(
          data: Theme.of(context).copyWith(
            colorScheme: const ColorScheme.light(
              primary: Color(0xFF3F1D8B),
              onPrimary: Colors.white,
              onSurface: Color(0xFF0B1C30),
            ),
          ),
          child: child!,
        );
      },
    );

    if (picked != null) {
      setState(() {
        _selectedExpiryDate = picked;
        _expiryDateCtrl.text = DateFormat('yyyy-MM-dd').format(picked);
      });
    }
  }

  void _showZoomableImage(Uint8List bytes) {
    showDialog(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: Colors.transparent,
        insetPadding: const EdgeInsets.all(12),
        child: Stack(
          alignment: Alignment.topRight,
          children: [
            InteractiveViewer(
              panEnabled: true,
              minScale: 0.8,
              maxScale: 4.0,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: Image.memory(
                  bytes,
                  fit: BoxFit.contain,
                ),
              ),
            ),
            IconButton(
              icon: const Icon(Icons.close, color: Colors.white, size: 28),
              onPressed: () => Navigator.of(ctx).pop(),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _onSaveInsurance() async {
    if (_isSubmitting) return;
    if (!_formKey.currentState!.validate()) {
      return;
    }

    setState(() => _isSubmitting = true);

    final provider = _providerCtrl.text.trim();
    final policyNum = _policyNumberCtrl.text.trim();
    final groupNum = _groupNumberCtrl.text.trim();
    final memberName = _memberNameCtrl.text.trim();
    final expiry = _expiryDateCtrl.text.trim();
    final notes = _notesCtrl.text.trim();

    final payload = {
      'providerName': provider,
      'policyNumber': policyNum,
      'groupNumber': groupNum.isNotEmpty ? groupNum : null,
      'memberName': memberName.isNotEmpty ? memberName : null,
      'insuranceType': _selectedInsuranceType,
      'isPrimary': _isPrimary,
      'expiryDate': expiry.isNotEmpty ? expiry : null,
      'coverageDetails': notes.isNotEmpty ? notes : '$_selectedInsuranceType Policy',
      'attachmentId': widget.attachmentId,
      'documentUrl': widget.attachedDocumentUrl,
      if (!widget.isEditMode) 'status': 'DRAFT',
    };

    try {
      final docName = widget.attachedDocumentName ?? 'insurance_scanned_card.png';
      final res = (widget.isEditMode && widget.policyId != null && widget.policyId!.isNotEmpty)
          ? await MockInsuranceRepository.instance.updatePolicy(
              widget.policyId!,
              payload,
              frontFileBytes: widget.fileBytes,
              frontFilename: widget.fileBytes != null ? docName : null,
              frontMimeType: 'image/png',
            )
          : await MockInsuranceRepository.instance.createPolicy(
              payload,
              frontFileBytes: widget.fileBytes,
              frontFilename: widget.fileBytes != null ? docName : null,
              frontMimeType: 'image/png',
            );

      if (res.isSuccess) {
        if (widget.fileBytes != null && res.data != null && res.data!.id.isNotEmpty) {
          MockInsuranceRepository.instance.cacheDocumentBytes(
            res.data!.id,
            Uint8List.fromList(widget.fileBytes!),
          );
          if (res.data!.attachmentId != null && res.data!.attachmentId!.isNotEmpty) {
            MockInsuranceRepository.instance.cacheDocumentBytes(
              res.data!.attachmentId!,
              Uint8List.fromList(widget.fileBytes!),
            );
          }
        }

        await MockInsuranceRepository.instance.syncWithBackend();

        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                'Insurance Card saved successfully!',
                style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w600),
              ),
              backgroundColor: const Color(0xFF006D76),
              behavior: SnackBarBehavior.floating,
            ),
          );
          if (widget.fromOnboarding) {
            Navigator.of(context).pop(<String, dynamic>{
              'saved': true,
              'providerName': provider,
              'policyNumber': policyNum,
              'groupNumber': groupNum,
            });
          } else {
            Navigator.of(context).pushNamedAndRemoveUntil(
              AppRoutes.insuranceDashboard,
              (route) => route.isFirst,
            );
          }
        }
      } else {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(
              content: Text(
                res.errorMessage ?? 'Failed to save insurance policy',
                style: GoogleFonts.plusJakartaSans(fontSize: 13),
              ),
              backgroundColor: const Color(0xFFBA1A1A),
              behavior: SnackBarBehavior.floating,
            ),
          );
        }
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Error saving insurance: $e'),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isSubmitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final attachedFile = widget.attachedDocumentName;
    final fileBytes = widget.fileBytes;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: AppBar(
        title: Text(
          widget.isEditMode ? 'Edit Insurance Details' : 'Review Insurance Details',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
        backgroundColor: const Color(0xFFF8F9FF),
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF28006D)),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          child: Form(
            key: _formKey,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (fileBytes != null && fileBytes.isNotEmpty) ...[
                  GestureDetector(
                    onTap: () => _showZoomableImage(Uint8List.fromList(fileBytes)),
                    child: Container(
                      width: double.infinity,
                      height: 190,
                      margin: const EdgeInsets.only(bottom: 20),
                      decoration: BoxDecoration(
                        color: Colors.black,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: const Color(0xFFCBC4D4).withOpacity(0.5)),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1A000000),
                            blurRadius: 12,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: Stack(
                          alignment: Alignment.center,
                          children: [
                            Positioned.fill(
                              child: Image.memory(
                                Uint8List.fromList(fileBytes),
                                fit: BoxFit.contain,
                              ),
                            ),
                            Positioned(
                              right: 10,
                              bottom: 10,
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                                decoration: BoxDecoration(
                                  color: Colors.black.withOpacity(0.7),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.zoom_in, color: Colors.white, size: 16),
                                    const SizedBox(width: 4),
                                    Text(
                                      'Pinch to Zoom',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: Colors.white,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ] else if (attachedFile != null && attachedFile.isNotEmpty) ...[
                  Container(
                    padding: const EdgeInsets.all(12),
                    margin: const EdgeInsets.only(bottom: 20),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFD0E1FD)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.attach_file, color: Color(0xFF3F1D8B), size: 20),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Attached: $attachedFile',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF28006D),
                            ),
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Insurance Name / Provider Name (Required)
                Text(
                  'Insurance Provider Name *',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _providerCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. Star Health, BlueCross, HDFC ERGO',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.business, color: Color(0xFF3F1D8B), size: 20),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter provider name';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Policy Number (Required)
                Text(
                  'Policy / Member Number *',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _policyNumberCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. POL-9988776655',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.numbers, color: Color(0xFF3F1D8B), size: 20),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) {
                      return 'Please enter policy number';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Member / Insured Person Name
                Text(
                  'Insured Member Name',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _memberNameCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. John Doe',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.person_outline, color: Color(0xFF3F1D8B), size: 20),
                  ),
                ),
                const SizedBox(height: 18),

                // Insurance Type (Required, Selectable)
                Text(
                  'Insurance Type *',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                DropdownButtonFormField<String>(
                  value: _selectedInsuranceType,
                  decoration: InputDecoration(
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.category, color: Color(0xFF3F1D8B), size: 20),
                  ),
                  items: _insuranceTypes.map((type) {
                    return DropdownMenuItem<String>(
                      value: type,
                      child: Text(
                        type,
                        style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0B1C30)),
                      ),
                    );
                  }).toList(),
                  onChanged: (val) {
                    if (val != null) {
                      setState(() => _selectedInsuranceType = val);
                    }
                  },
                ),
                const SizedBox(height: 18),

                // Valid Up To / Expiry Date (Optional - not all cards have expiry)
                Text(
                  'Valid Up To (Expiry Date)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _expiryDateCtrl,
                  readOnly: true,
                  onTap: _selectExpiryDate,
                  decoration: InputDecoration(
                    hintText: 'YYYY-MM-DD (Optional)',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.calendar_today, color: Color(0xFF3F1D8B), size: 20),
                    suffixIcon: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (_expiryDateCtrl.text.isNotEmpty)
                          IconButton(
                            icon: const Icon(Icons.clear, size: 18, color: Color(0xFF757575)),
                            onPressed: () {
                              setState(() {
                                _selectedExpiryDate = null;
                                _expiryDateCtrl.clear();
                              });
                            },
                          ),
                        IconButton(
                          icon: const Icon(Icons.date_range, color: Color(0xFF3F1D8B)),
                          onPressed: _selectExpiryDate,
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Group Number (Optional)
                Text(
                  'Group Number (Optional)',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _groupNumberCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. GRP-100200',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.group_work_outlined, color: Color(0xFF3F1D8B), size: 20),
                  ),
                ),
                const SizedBox(height: 18),

                // Coverage Details / Notes (Optional)
                Text(
                  'Coverage Details / Notes',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _notesCtrl,
                  maxLines: 2,
                  decoration: InputDecoration(
                    hintText: 'e.g. Inpatient, Outpatient, Copay details',
                    hintStyle: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF9CA3AF)),
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                    prefixIcon: const Icon(Icons.description_outlined, color: Color(0xFF3F1D8B), size: 20),
                  ),
                ),
                const SizedBox(height: 18),

                // Primary Insurance Checkbox
                Row(
                  children: [
                    Checkbox(
                      value: _isPrimary,
                      activeColor: const Color(0xFF3F1D8B),
                      onChanged: (val) {
                        setState(() => _isPrimary = val ?? false);
                      },
                    ),
                    Expanded(
                      child: Text(
                        'Set as primary insurance policy',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 28),

                // Save Insurance & Cancel Buttons
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: _isSubmitting ? null : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          side: const BorderSide(color: Color(0xFFCBC4D4)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                        ),
                        child: Text(
                          'Cancel',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: ElevatedButton(
                        onPressed: _isSubmitting ? null : _onSaveInsurance,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF3F1D8B),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          elevation: 0,
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 20,
                                height: 20,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : Text(
                                'Save Insurance',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                  color: Colors.white,
                                ),
                              ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
