import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/theme/app_colors.dart';
import 'package:care_id_patient_app/core/state/app_data_sync_manager.dart';
import '../../data/health_records_service.dart';

/// Screen enabling patient to explicitly confirm which CareID Record Category
/// the verified extracted document should be saved into.
class ChooseRecordCategoryPage extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const ChooseRecordCategoryPage({super.key, this.initialData});

  @override
  State<ChooseRecordCategoryPage> createState() => _ChooseRecordCategoryPageState();
}

class _ChooseRecordCategoryPageState extends State<ChooseRecordCategoryPage> {
  Map<String, dynamic> _data = {};
  String _selectedCategory = 'GENERAL_MEDICAL'; // 'GENERAL_MEDICAL', 'LAB_REPORT', 'CLINICAL_NOTE', 'DENTAL', 'VISION', 'PET', 'FAMILY'
  String _preservedMedicalCategory = 'GENERAL_MEDICAL';
  bool _isSaving = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data.isEmpty) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        _data = Map<String, dynamic>.from(args);
      } else if (widget.initialData != null) {
        _data = Map<String, dynamic>.from(widget.initialData!);
      }

      final detectedCat = (_data['category']?.toString() ?? '').trim().toUpperCase();
      if (detectedCat == 'DENTAL' || detectedCat.startsWith('DENTAL_')) {
        _selectedCategory = 'DENTAL';
      } else if (detectedCat == 'VISION' ||
          detectedCat.startsWith('VISION_') ||
          detectedCat.startsWith('OPHTHAL') ||
          detectedCat.startsWith('RETINAL') ||
          detectedCat.startsWith('OPTICAL')) {
        _selectedCategory = 'VISION';
      } else if (detectedCat == 'PET' ||
          detectedCat.startsWith('PET_') ||
          detectedCat.contains('VETERINAR')) {
        _selectedCategory = 'PET';
      } else if (detectedCat == 'LAB_REPORT' ||
          detectedCat == 'LAB_RESULT' ||
          detectedCat == 'LABORATORY') {
        _selectedCategory = 'LAB_REPORT';
        _preservedMedicalCategory = 'LAB_REPORT';
      } else if (detectedCat == 'CLINICAL_NOTE' ||
          detectedCat == 'CLINICAL' ||
          detectedCat == 'SOAP' ||
          detectedCat == 'PROGRESS_NOTE') {
        _selectedCategory = 'CLINICAL_NOTE';
        _preservedMedicalCategory = 'CLINICAL_NOTE';
      } else {
        _selectedCategory = 'GENERAL_MEDICAL';
        _preservedMedicalCategory = 'GENERAL_MEDICAL';
      }
    }
  }

  Future<void> _handleConfirmAndSave() async {
    if (_isSaving) return;

    if (_selectedCategory == 'FAMILY') {
      Navigator.of(context).pushNamed(
        AppRoutes.chooseFamilyMember,
        arguments: _data,
      );
      return;
    }

    setState(() => _isSaving = true);

    final title = _data['title']?.toString() ?? 'Clinical Health Document';
    final doctor = _data['attendingDoctor']?.toString() ?? 'Attending Clinician';
    final facility = _data['facilityName']?.toString() ?? 'Medical Center';
    final notes = _data['clinicalNotes']?.toString() ?? _data['summaryText']?.toString() ?? 'Extracted via CareID Gemini AI OCR.';
    final rawBytes = _data['fileBytes'];
    final fileBytes = rawBytes is Uint8List
        ? rawBytes
        : (rawBytes is List<int> ? Uint8List.fromList(rawBytes) : null);
    final filename = _data['filename']?.toString() ?? 'scanned_record.jpg';
    final mimeType = _data['mimeType']?.toString() ?? 'image/jpeg';
    final recordType = _selectedCategory == 'VISION'
        ? 'Optometry Prescription'
        : _selectedCategory == 'DENTAL'
            ? 'Dental Examination'
            : _selectedCategory == 'PET'
                ? (_data['documentType']?.toString() ?? 'Veterinary Record')
                : _selectedCategory == 'CLINICAL_NOTE'
                    ? (_data['documentType']?.toString() ?? 'Clinical Note')
                    : (_data['documentType']?.toString() ?? 'Laboratory Report');

    try {
      dynamic response;
      if (fileBytes != null && fileBytes.isNotEmpty) {
        response = await HealthRecordsService.instance.uploadRecordDirect(
          title: title,
          fileBytes: fileBytes,
          fileName: filename,
          category: _selectedCategory,
          recordType: recordType,
          doctorName: doctor,
          facilityName: facility,
          notes: notes,
          mimeType: mimeType,
        );
      } else {
        response = await HealthRecordsService.instance.createRecord(
          title: title,
          category: _selectedCategory,
          recordType: recordType,
          chiefComplaint: _data['documentedDiagnosis']?.toString() ?? 'Clinical Record Extraction',
          clinicalNotes: notes,
          treatmentPlan: 'Document stored in CareID patient profile.',
          attendingDoctor: doctor,
          facilityName: facility,
          date: _data['documentDate']?.toString() ?? DateTime.now().toIso8601String(),
        );
      }

      if (!mounted) return;

      if (response.isSuccess) {
        AppDataSyncManager.instance.notifyRecordsUpdated();
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.recordSavedSuccess,
          (route) => route.isFirst,
          arguments: {
            'category': _selectedCategory,
            'title': title,
          },
        );
      } else {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save record: ${response.errorMessage ?? "Server error"}'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving record: $e'),
          backgroundColor: const Color(0xFFEF4444),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8FAFC),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        title: Text(
          'Choose Record Destination',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF0F172A),
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.arrow_back, color: Color(0xFF0F172A)),
          onPressed: () => Navigator.of(context).pop(),
        ),
      ),
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Where would you like to save this record?',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Select the appropriate CareID category for organized clinical tracking.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 20),

                    // Category Option 1: Medical / Health Records
                    _buildCategoryOption(
                      keyId: 'GENERAL_MEDICAL',
                      title: 'Medical / Health Records',
                      description: 'Prescriptions, lab reports, discharge summaries, hospital records',
                      icon: Icons.medical_services_outlined,
                      color: const Color(0xFF0284C7),
                    ),
                    const SizedBox(height: 12),

                    // Category Option 2: Dental Records
                    _buildCategoryOption(
                      keyId: 'DENTAL',
                      title: 'Dental Records',
                      description: 'Teeth examinations, clinic invoices, scaling and cleaning reports',
                      icon: Icons.sentiment_satisfied_alt_outlined,
                      color: const Color(0xFFD97706),
                    ),
                    const SizedBox(height: 12),

                    // Category Option 3: Vision Records
                    _buildCategoryOption(
                      keyId: 'VISION',
                      title: 'Vision Records',
                      description: 'Optometry refraction prescriptions, OD/OS numbers, optical scans',
                      icon: Icons.visibility_outlined,
                      color: const Color(0xFF7C3AED),
                    ),
                    const SizedBox(height: 12),

                    // Category Option 4: Pet Records
                    _buildCategoryOption(
                      keyId: 'PET',
                      title: 'Pet Records',
                      description: 'Veterinary examinations, pet vaccinations, and companion lab tests',
                      icon: Icons.pets_rounded,
                      color: const Color(0xFF00696B),
                    ),
                    const SizedBox(height: 12),

                    // Category Option 5: Family Records
                    _buildCategoryOption(
                      keyId: 'FAMILY',
                      title: 'Family Records',
                      description: 'Save under authorized linked family member or dependent profile',
                      icon: Icons.family_restroom_outlined,
                      color: const Color(0xFF059669),
                    ),
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  // Confirmation Notice
                  Container(
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF1F5F9),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.info_outline, size: 18, color: Color(0xFF475569)),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Original scanned image and extracted fields will be permanently stored under your profile.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              color: const Color(0xFF475569),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  // Action Buttons
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFF334155),
                            side: const BorderSide(color: Color(0xFFCBD5E1)),
                            minimumSize: const Size(double.infinity, 52),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            'Back to Review',
                            style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 2,
                        child: ElevatedButton.icon(
                          onPressed: _isSaving ? null : _handleConfirmAndSave,
                          icon: _isSaving
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                                )
                              : const Icon(Icons.check, size: 18),
                          label: Text(
                            _isSaving ? 'Saving...' : 'Confirm & Save',
                            style: GoogleFonts.plusJakartaSans(
                              fontWeight: FontWeight.w700,
                              fontSize: 15,
                            ),
                          ),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                            minimumSize: const Size(double.infinity, 52),
                            elevation: 2,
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
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildCategoryOption({
    required String keyId,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
  }) {
    final isSelected = keyId == 'GENERAL_MEDICAL'
        ? (_selectedCategory == 'GENERAL_MEDICAL' ||
            _selectedCategory == 'LAB_REPORT' ||
            _selectedCategory == 'CLINICAL_NOTE')
        : _selectedCategory == keyId;

    return GestureDetector(
      onTap: () => setState(() {
        _selectedCategory = keyId == 'GENERAL_MEDICAL'
            ? _preservedMedicalCategory
            : keyId;
      }),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: isSelected ? color : const Color(0xFFE2E8F0),
            width: isSelected ? 2.0 : 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: isSelected ? color.withOpacity(0.08) : const Color(0x04000000),
              blurRadius: 8,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Row(
          children: [
            Container(
              width: 48,
              height: 48,
              decoration: BoxDecoration(
                color: isSelected ? color.withOpacity(0.12) : const Color(0xFFF1F5F9),
                shape: BoxShape.circle,
              ),
              child: Icon(
                icon,
                color: isSelected ? color : const Color(0xFF64748B),
                size: 24,
              ),
            ),
            const SizedBox(width: 16),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: isSelected ? color : const Color(0xFF0F172A),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    description,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      color: const Color(0xFF64748B),
                      height: 1.3,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            Icon(
              isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
              color: isSelected ? color : const Color(0xFFCBD5E1),
              size: 22,
            ),
          ],
        ),
      ),
    );
  }
}
