import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/network/api_client.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/state/app_data_sync_manager.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import 'package:care_id_patient_app/features/pet/data/pet_service.dart';
import '../../data/health_records_service.dart';
import '../../data/confirmed_ocr_notes.dart';

/// Screen enabling patient to explicitly confirm the clinical ownership
/// destination (SELF, FAMILY MEMBER, or PET) for the verified extracted record.
class ChooseRecordCategoryPage extends StatefulWidget {
  final Map<String, dynamic>? initialData;
  final Future<List<Map<String, dynamic>>> Function()? familyLoaderOverride;
  final Future<List<Map<String, dynamic>>> Function()? petLoaderOverride;

  const ChooseRecordCategoryPage({
    super.key,
    this.initialData,
    this.familyLoaderOverride,
    this.petLoaderOverride,
  });

  @override
  State<ChooseRecordCategoryPage> createState() => _ChooseRecordCategoryPageState();
}

class _ChooseRecordCategoryPageState extends State<ChooseRecordCategoryPage> {
  Map<String, dynamic> _data = {};
  String _resolvedCategory = 'GENERAL_MEDICAL';
  String _selectedDestination = 'SELF'; // 'SELF' | 'FAMILY_MEMBER' | 'PET'

  List<Map<String, dynamic>> _familyMembers = [];
  bool _loadingFamily = false;
  String? _familyError;
  String? _selectedMemberId;

  List<Map<String, dynamic>> _pets = [];
  bool _loadingPets = false;
  String? _petError;
  String? _selectedPetId;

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

      _resolvedCategory = _normalizePreservedCategory(
        (_data['petCategory'] ?? _data['recordCategory'] ?? _data['category'])?.toString(),
      );
      final preselectedDest = (_data['recipientType']?.toString() ?? '').trim().toUpperCase();
      if (preselectedDest == 'FAMILY_MEMBER' || (_data['familyMemberId']?.toString().isNotEmpty ?? false)) {
        _selectedDestination = 'FAMILY_MEMBER';
        _selectedMemberId = _data['familyMemberId']?.toString();
        _loadFamilyMembers();
      } else if (preselectedDest == 'PET' || (_data['petId']?.toString().isNotEmpty ?? false)) {
        _selectedDestination = 'PET';
        _selectedPetId = _data['petId']?.toString();
        _loadPets();
      } else {
        _selectedDestination = 'SELF';
      }
    }
  }

  String _normalizePreservedCategory(String? raw) {
    final token = (raw ?? '').trim().toUpperCase();
    if (token == 'VACCINATION' || token == 'VACCINE' || token == 'IMMUNIZATION') {
      return 'VACCINATION';
    }
    if (token == 'CLINICAL_RECORD' || token == 'CLINICAL RECORD') {
      return 'CLINICAL_RECORD';
    }
    if (token == 'MEDICAL_RECORD' || token == 'MEDICAL RECORD') {
      return 'MEDICAL_RECORD';
    }
    if (token == 'LAB_REPORT' || token == 'LAB_RESULT' || token == 'LABORATORY') {
      return 'LAB_REPORT';
    }
    if (token == 'CLINICAL_REPORT' || token == 'GENERAL_MEDICAL_REPORT' || token == 'DISCHARGE_SUMMARY') {
      return 'CLINICAL_REPORT';
    }
    if (token == 'IMAGING_RECORD' || token == 'IMAGING' || token == 'RADIOLOGY') {
      return 'IMAGING_RECORD';
    }
    if (token == 'CLINICAL_NOTE' || token == 'CLINICAL') {
      return 'CLINICAL_NOTE';
    }
    if (token == 'DENTAL' || token.startsWith('DENTAL_')) {
      return 'DENTAL';
    }
    if (token == 'VISION' || token.startsWith('VISION_') || token.startsWith('OPHTHAL')) {
      return 'VISION';
    }
    return 'GENERAL_MEDICAL';
  }

  String _categoryDisplayLabel(String cat) {
    switch (cat) {
      case 'VACCINATION':
        return 'Pet Record • Vaccination';
      case 'CLINICAL_RECORD':
        return 'Pet Record • Clinical Record';
      case 'MEDICAL_RECORD':
        return 'Pet Record • Medical Record';
      case 'LAB_REPORT':
        return 'Record • Report • Lab Report';
      case 'CLINICAL_REPORT':
        return 'Record • Report • Clinical Report';
      case 'IMAGING_RECORD':
        return 'Record • Report • Imaging Record';
      case 'CLINICAL_NOTE':
        return 'Record • Clinical Note';
      case 'DENTAL':
        return 'Dental Record';
      case 'VISION':
        return 'Vision Record';
      default:
        return 'Record';
    }
  }

  Future<void> _loadFamilyMembers() async {
    if (_loadingFamily) return;
    setState(() {
      _loadingFamily = true;
      _familyError = null;
    });
    try {
      List<Map<String, dynamic>> members;
      if (widget.familyLoaderOverride != null) {
        members = await widget.familyLoaderOverride!();
      } else {
        final res = await FamilyService.instance.getMembers();
        if (!mounted) return;
        if (!res.isSuccess || res.data == null) {
          setState(() {
            _loadingFamily = false;
            _familyError = res.errorMessage ?? 'Failed to load family members.';
          });
          return;
        }
        members = res.data!;
      }
      if (!mounted) return;
      setState(() {
        _familyMembers = members;
        _loadingFamily = false;
        if (_selectedMemberId != null &&
            !_familyMembers.any((m) => m['id']?.toString() == _selectedMemberId)) {
          _selectedMemberId = null;
        }
        if (_selectedMemberId == null && _familyMembers.length == 1) {
          _selectedMemberId = _familyMembers.first['id']?.toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingFamily = false;
        _familyError = 'Failed to load family members: $e';
      });
    }
  }

  Future<void> _loadPets() async {
    if (_loadingPets) return;
    setState(() {
      _loadingPets = true;
      _petError = null;
    });
    try {
      List<Map<String, dynamic>> pets;
      if (widget.petLoaderOverride != null) {
        pets = await widget.petLoaderOverride!();
      } else {
        final res = await PetService.instance.getPets();
        if (!mounted) return;
        if (!res.isSuccess || res.data == null) {
          setState(() {
            _loadingPets = false;
            _petError = res.errorMessage ?? 'Failed to load pet profiles.';
          });
          return;
        }
        pets = res.data!;
      }
      if (!mounted) return;
      setState(() {
        _pets = pets;
        _loadingPets = false;
        if (_selectedPetId != null &&
            !_pets.any((p) => p['id']?.toString() == _selectedPetId)) {
          _selectedPetId = null;
        }
        if (_selectedPetId == null && _pets.length == 1) {
          _selectedPetId = _pets.first['id']?.toString();
        }
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _loadingPets = false;
        _petError = 'Failed to load pet profiles: $e';
      });
    }
  }

  void _selectDestination(String dest) {
    final lockedToFamily = _data['lockOwner'] == true &&
        (_data['familyMemberId']?.toString().trim().isNotEmpty ?? false);
    if (lockedToFamily && dest != 'FAMILY_MEMBER') {
      return;
    }
    setState(() {
      _selectedDestination = dest;
    });
    if (dest == 'FAMILY_MEMBER' && _familyMembers.isEmpty) {
      _loadFamilyMembers();
    } else if (dest == 'PET' && _pets.isEmpty) {
      _loadPets();
    }
  }

  Future<void> _handleConfirmAndSave() async {
    if (_isSaving) return;

    if (_selectedDestination == 'FAMILY_MEMBER' &&
        (_selectedMemberId == null || _selectedMemberId!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a linked family member before saving.'),
          backgroundColor: Color(0xFF92400E),
        ),
      );
      return;
    }

    if (_selectedDestination == 'PET' &&
        (_selectedPetId == null || _selectedPetId!.trim().isEmpty)) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select an owned pet profile before saving.'),
          backgroundColor: Color(0xFF92400E),
        ),
      );
      return;
    }

    setState(() => _isSaving = true);

    if (_selectedDestination == 'PET') {
      final explicitPetCat = [
        _data['petCategory'],
        _data['recordCategory'],
        _data['documentCategory'],
        _data['subCategory'],
        _resolvedCategory,
      ]
          .where((e) => e != null && e.toString().trim().isNotEmpty)
          .map((e) => e.toString().trim().toUpperCase())
          .firstWhere(
            (token) =>
                token == 'VACCINATION' ||
                token == 'CLINICAL_RECORD' ||
                token == 'MEDICAL_RECORD' ||
                token.contains('VACCIN') ||
                token.contains('IMMUNIZ') ||
                token.contains('CLINICAL RECORD') ||
                token.contains('MEDICAL RECORD'),
            orElse: () => '',
          );

      String? normalizedPetCategory;
      if (explicitPetCat.contains('VACCIN') || explicitPetCat.contains('IMMUNIZ')) {
        normalizedPetCategory = 'VACCINATION';
      } else if (explicitPetCat.contains('CLINICAL')) {
        normalizedPetCategory = 'CLINICAL_RECORD';
      } else if (explicitPetCat.contains('MEDICAL')) {
        normalizedPetCategory = 'MEDICAL_RECORD';
      }

      if (normalizedPetCategory != null) {
        _data['petCategory'] = normalizedPetCategory;
        _data['recordCategory'] = normalizedPetCategory;
        _data['documentCategory'] = normalizedPetCategory;
      }
    }

    final title = _data['title']?.toString() ?? 'Clinical Health Document';
    final doctor = _data['attendingDoctor']?.toString() ?? '';
    final facility = _data['facilityName']?.toString() ?? '';
    final notes = confirmedOcrNotes(_data);
    final rawBytes = _data['fileBytes'];
    final fileBytes = rawBytes is Uint8List
        ? rawBytes
        : (rawBytes is List<int> ? Uint8List.fromList(rawBytes) : null);
    final filename = _data['filename']?.toString() ?? 'scanned_record.jpg';
    final mimeType = _data['mimeType']?.toString() ?? 'image/jpeg';
    final explicitSub = _data['subCategory']?.toString().trim();
    final recordType = (explicitSub != null && explicitSub.isNotEmpty)
        ? explicitSub
        : (_data['documentType']?.toString() ?? 'Medical Document');

    final String? familyMemberId =
        _selectedDestination == 'FAMILY_MEMBER' ? _selectedMemberId : null;
    final String? petId = _selectedDestination == 'PET' ? _selectedPetId : null;

    try {
      dynamic response;
      final ocrJobId = _data['ocrJobId']?.toString().trim();
      if (ocrJobId != null && ocrJobId.isNotEmpty) {
        // Re-evaluate subject & idempotently publish/update the single canonical
        // record linked to this OCR job and its original attachment.
        final reevalRes = await ApiClient.instance.post(
          '/ocr/jobs/${Uri.encodeComponent(ocrJobId)}/reevaluate-subject',
          body: {
            'confirmSave': true,
            'recipientType': _selectedDestination,
            'category': _resolvedCategory,
            'subCategory': recordType,
            'title': title,
            if (_data['documentDate'] != null &&
                _data['documentDate'].toString().trim().isNotEmpty)
              'serviceDate': _data['documentDate'].toString().trim(),
            if (doctor.trim().isNotEmpty) 'providerName': doctor.trim(),
            if (facility.trim().isNotEmpty) 'facilityName': facility.trim(),
            if (notes.trim().isNotEmpty) 'clinicalNotes': notes.trim(),
            if (petId != null) 'petId': petId,
            if (familyMemberId != null) 'familyMemberId': familyMemberId,
          },
        );
        response = reevalRes;
        final documentedDiagnosis =
            _data['documentedDiagnosis']?.toString().trim() ?? '';
        if (reevalRes.isSuccess && documentedDiagnosis.isNotEmpty) {
          String? canonicalRecordId = _data['medicalRecordId']?.toString().trim();
          if (reevalRes.data is Map) {
            final jobMap = Map<String, dynamic>.from(reevalRes.data as Map);
            final inner = jobMap['data'] is Map
                ? Map<String, dynamic>.from(jobMap['data'] as Map)
                : jobMap;
            final att = inner['attachment'] is Map
                ? Map<String, dynamic>.from(inner['attachment'] as Map)
                : null;
            final resolvedFromJob =
                inner['publishedMedicalRecordId']?.toString().trim() ??
                inner['publishedRecordId']?.toString().trim() ??
                inner['medicalRecordId']?.toString().trim() ??
                att?['medicalRecordId']?.toString().trim();
            if (resolvedFromJob != null && resolvedFromJob.isNotEmpty) {
              canonicalRecordId = resolvedFromJob;
            }
          }
          // reevaluate-subject (confirmSave: true) already persists subject ownership
          // (petId/familyMemberId), title, category, subCategory, clinicalNotes, and attachment.
          // Only sync chiefComplaint if present, using strictly UpdateMedicalRecordDto fields
          // (never petId or familyMemberId), and never fail an already-succeeded save.
          if (canonicalRecordId != null && canonicalRecordId.isNotEmpty) {
            try {
              await HealthRecordsService.instance.updateRecord(
                canonicalRecordId,
                {'chiefComplaint': documentedDiagnosis},
              );
            } catch (_) {
              // Ignore optional follow-up errors; canonical record is already saved.
            }
          }
        }
      } else if (fileBytes != null && fileBytes.isNotEmpty) {
        response = await HealthRecordsService.instance.uploadRecordDirect(
          title: title,
          fileBytes: fileBytes,
          fileName: filename,
          category: _resolvedCategory,
          recordType: recordType,
          doctorName: doctor,
          facilityName: facility,
          notes: notes,
          chiefComplaint: _data['documentedDiagnosis']?.toString(),
          serviceDate: _data['documentDate']?.toString(),
          mimeType: mimeType,
          familyMemberId: familyMemberId,
          petId: petId,
        );
      } else {
        response = await HealthRecordsService.instance.createRecord(
          title: title,
          category: _resolvedCategory,
          recordType: recordType,
          chiefComplaint: _data['documentedDiagnosis']?.toString() ?? '',
          clinicalNotes: notes,
          treatmentPlan: '',
          attendingDoctor: doctor,
          facilityName: facility,
          date: _data['documentDate']?.toString(),
          familyMemberId: familyMemberId,
          petId: petId,
        );
      }

      if (!mounted) return;

      if (response.isSuccess) {
        AppDataSyncManager.instance.notifyRecordsUpdated();
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.recordSavedSuccess,
          (route) => route.isFirst,
          arguments: {
            'category': _resolvedCategory,
            'title': title,
            'recipientType': _selectedDestination,
            if (familyMemberId != null) 'familyMemberId': familyMemberId,
            if (petId != null) 'petId': petId,
            if (_data['memberName'] != null) 'memberName': _data['memberName'],
            if (_data['relationship'] != null) 'relationship': _data['relationship'],
            if (_data['photoUrl'] != null) 'photoUrl': _data['photoUrl'],
            if (_data['returnToFamilySharedRecords'] == true)
              'returnToFamilySharedRecords': true,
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
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEFF4FF),
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(color: const Color(0xFF28006D).withValues(alpha: 0.2)),
                      ),
                      child: Text(
                        _categoryDisplayLabel(_resolvedCategory),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Who does this record belong to?',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF0F172A),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Select the clinical owner profile where this record and original scan should be stored.',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                    const SizedBox(height: 20),

                    _buildDestinationOption(
                      key: const Key('destination_option_self'),
                      destId: 'SELF',
                      title: 'SELF',
                      description: 'Save under your own CareID account holder profile',
                      icon: Icons.person_outline_rounded,
                      color: const Color(0xFF28006D),
                    ),
                    const SizedBox(height: 12),

                    _buildDestinationOption(
                      key: const Key('destination_option_family_member'),
                      destId: 'FAMILY_MEMBER',
                      title: 'FAMILY MEMBER',
                      description: 'Save under an authorized linked family member or dependent',
                      icon: Icons.family_restroom_outlined,
                      color: const Color(0xFF059669),
                    ),
                    if (_selectedDestination == 'FAMILY_MEMBER') ...[
                      const SizedBox(height: 10),
                      _buildFamilyPicker(),
                    ],
                    const SizedBox(height: 12),

                    _buildDestinationOption(
                      key: const Key('destination_option_pet'),
                      destId: 'PET',
                      title: 'PET',
                      description: 'Save under one of your registered companion pet profiles',
                      icon: Icons.pets_rounded,
                      color: const Color(0xFF00696B),
                    ),
                    if (_selectedDestination == 'PET') ...[
                      const SizedBox(height: 10),
                      _buildPetPicker(),
                    ],
                  ],
                ),
              ),
            ),

            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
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
                            'Original scanned document and verified metadata will be strictly isolated under the selected owner.',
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
                          key: const Key('destination_confirm_save_button'),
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
                            backgroundColor: const Color(0xFF28006D),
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

  Widget _buildFamilyPicker() {
    if (_loadingFamily) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_familyError != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _familyError!,
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF991B1B)),
              ),
            ),
            TextButton(onPressed: _loadFamilyMembers, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_familyMembers.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Text(
          'No linked family members found on your account.',
          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF92400E)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF059669).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Family Member',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF059669),
            ),
          ),
          const SizedBox(height: 8),
          ..._familyMembers.map((member) {
            final id = member['id']?.toString() ?? '';
            final name = member['fullName']?.toString() ?? 'Family Member';
            final rel = member['relationship']?.toString() ?? '';
            final selected = _selectedMemberId == id;
            return InkWell(
              key: Key('destination_family_member_$id'),
              onTap: () => setState(() => _selectedMemberId = id),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFFECFDF5) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      color: selected ? const Color(0xFF059669) : const Color(0xFF94A3B8),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        rel.isNotEmpty ? '$name ($rel)' : name,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: const Color(0xFF0F172A),
                        ),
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

  Widget _buildPetPicker() {
    if (_loadingPets) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    if (_petError != null) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFECACA)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _petError!,
                style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF991B1B)),
              ),
            ),
            TextButton(onPressed: _loadPets, child: const Text('Retry')),
          ],
        ),
      );
    }
    if (_pets.isEmpty) {
      return Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFFFFBEB),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFFDE68A)),
        ),
        child: Text(
          'No pets registered on your account.',
          style: GoogleFonts.plusJakartaSans(fontSize: 12, color: const Color(0xFF92400E)),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFF00696B).withValues(alpha: 0.35)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Select Pet Profile',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF00696B),
            ),
          ),
          const SizedBox(height: 8),
          ..._pets.map((pet) {
            final id = pet['id']?.toString() ?? '';
            final name = pet['name']?.toString() ?? 'Pet';
            final species = pet['species']?.toString() ?? '';
            final selected = _selectedPetId == id;
            return InkWell(
              key: Key('destination_pet_$id'),
              onTap: () => setState(() => _selectedPetId = id),
              borderRadius: BorderRadius.circular(10),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
                margin: const EdgeInsets.only(bottom: 6),
                decoration: BoxDecoration(
                  color: selected ? const Color(0xFFF0FDFA) : const Color(0xFFF8FAFC),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: selected ? const Color(0xFF00696B) : const Color(0xFFE2E8F0),
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      selected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                      color: selected ? const Color(0xFF00696B) : const Color(0xFF94A3B8),
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        species.isNotEmpty ? '$name ($species)' : name,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                          color: const Color(0xFF0F172A),
                        ),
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

  Widget _buildDestinationOption({
    Key? key,
    required String destId,
    required String title,
    required String description,
    required IconData icon,
    required Color color,
  }) {
    final isSelected = _selectedDestination == destId;

    return GestureDetector(
      key: key,
      onTap: () => _selectDestination(destId),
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
              color: isSelected ? color.withValues(alpha: 0.08) : const Color(0x04000000),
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
                color: isSelected ? color.withValues(alpha: 0.12) : const Color(0xFFF1F5F9),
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
