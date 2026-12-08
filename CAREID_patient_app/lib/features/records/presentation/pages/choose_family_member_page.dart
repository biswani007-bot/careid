import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/theme/app_colors.dart';
import 'package:care_id_patient_app/core/state/app_data_sync_manager.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import '../../data/health_records_service.dart';
import '../../data/confirmed_ocr_notes.dart';

/// Screen allowing patient to select which family member this scanned record belongs to.
class ChooseFamilyMemberPage extends StatefulWidget {
  final Map<String, dynamic>? initialData;

  const ChooseFamilyMemberPage({super.key, this.initialData});

  @override
  State<ChooseFamilyMemberPage> createState() => _ChooseFamilyMemberPageState();
}

class _ChooseFamilyMemberPageState extends State<ChooseFamilyMemberPage> {
  Map<String, dynamic> _data = {};
  List<Map<String, dynamic>> _familyMembers = [];
  String? _selectedMemberId;
  Map<String, dynamic>? _selectedMember;
  bool _isLoading = true;
  bool _isSaving = false;
  String? _errorMessage;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_data.isEmpty) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map<String, dynamic>) {
        _data = Map<String, dynamic>.from(args);
      } else if (widget.initialData != null) {
        _data = Map<String, dynamic>.from(widget.initialData!);
      }
      _loadFamilyMembers();
    }
  }

  Future<void> _loadFamilyMembers() async {
    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final res = await FamilyService.instance.getMembers();
      if (!mounted) return;

      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        setState(() {
          _familyMembers = res.data!;
          _selectedMemberId = _familyMembers.first['id']?.toString();
          _selectedMember = _familyMembers.first;
          _isLoading = false;
        });
      } else {
        setState(() {
          _isLoading = false;
          _errorMessage = res.errorMessage ?? 'No linked family members found.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = 'Failed to load family members: $e';
      });
    }
  }

  Future<void> _handleConfirmAndSave() async {
    if (_isSaving || _selectedMember == null) return;
    setState(() => _isSaving = true);

    final memberName = _selectedMember!['fullName']?.toString() ?? 'Family Member';
    final memberId = _selectedMember!['id']?.toString();
    if (memberId == null || memberId.trim().isEmpty) {
      setState(() => _isSaving = false);
      return;
    }
    final title = _data['title']?.toString() ?? 'Family Health Document ($memberName)';
    final doctor = _data['attendingDoctor']?.toString() ?? '';
    final facility = _data['facilityName']?.toString() ?? '';
    final notes = confirmedOcrNotes(_data);
    final fileBytes = _data['fileBytes'] as Uint8List?;
    final filename = _data['filename']?.toString() ?? 'family_record.jpg';
    final mimeType = _data['mimeType']?.toString() ?? 'image/jpeg';
    final recordType = _data['documentType']?.toString() ?? 'Family Medical Record';

    final preservedCategory = _data['category']?.toString().trim().isNotEmpty == true
        ? _data['category'].toString().trim()
        : 'GENERAL_MEDICAL';
    try {
      dynamic response;
      if (fileBytes != null && fileBytes.isNotEmpty) {
        response = await HealthRecordsService.instance.uploadRecordDirect(
          title: title,
          fileBytes: fileBytes,
          fileName: filename,
          category: preservedCategory,
          recordType: recordType,
          doctorName: doctor,
          facilityName: facility,
          notes: notes,
          chiefComplaint: _data['documentedDiagnosis']?.toString(),
          serviceDate: _data['documentDate']?.toString(),
          mimeType: mimeType,
          familyMemberId: memberId,
        );
      } else {
        response = await HealthRecordsService.instance.createRecord(
          title: title,
          category: preservedCategory,
          recordType: recordType,
          chiefComplaint: _data['documentedDiagnosis']?.toString() ?? '',
          clinicalNotes: notes,
          treatmentPlan: '',
          attendingDoctor: doctor,
          facilityName: facility,
          date: _data['documentDate']?.toString() ?? DateTime.now().toIso8601String(),
          familyMemberId: memberId,
        );
      }

      if (!mounted) return;

      if (response.isSuccess) {
        AppDataSyncManager.instance.notifyRecordsUpdated();
        Navigator.of(context).pushNamedAndRemoveUntil(
          AppRoutes.sharedMedicalRecords,
          (route) => route.isFirst,
          arguments: {
            'familyMemberId': memberId,
            'memberName': memberName,
            'title': title,
          },
        );
      } else {
        setState(() => _isSaving = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Failed to save family record: ${response.errorMessage ?? "Server error"}'),
            backgroundColor: const Color(0xFFEF4444),
          ),
        );
      }
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Error saving family record: $e'),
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
          'Choose Family Member',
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
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Select Linked Family Member',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF0F172A),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Scanned health records will be safely linked to this family member profile.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 20),

              if (_isLoading)
                const Expanded(
                  child: Center(
                    child: CircularProgressIndicator(color: Color(0xFF0284C7)),
                  ),
                )
              else if (_errorMessage != null)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.people_outline, size: 48, color: Color(0xFF94A3B8)),
                        const SizedBox(height: 12),
                        Text(
                          _errorMessage!,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            color: const Color(0xFF64748B),
                          ),
                        ),
                        const SizedBox(height: 16),
                        ElevatedButton(
                          onPressed: _loadFamilyMembers,
                          style: ElevatedButton.styleFrom(
                            backgroundColor: const Color(0xFF0284C7),
                            foregroundColor: Colors.white,
                          ),
                          child: const Text('Retry'),
                        ),
                      ],
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView.separated(
                    itemCount: _familyMembers.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 12),
                    itemBuilder: (ctx, idx) {
                      final m = _familyMembers[idx];
                      final id = m['id']?.toString() ?? '';
                      final name = m['fullName']?.toString() ?? 'Family Member';
                      final rel = m['relationship']?.toString() ?? 'Member';
                      final isSelected = _selectedMemberId == id;
                      final isDep = m['isDependent'] == true;

                      return GestureDetector(
                        onTap: () {
                          setState(() {
                            _selectedMemberId = id;
                            _selectedMember = m;
                          });
                        },
                        behavior: HitTestBehavior.opaque,
                        child: AnimatedContainer(
                          duration: const Duration(milliseconds: 200),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(
                              color: isSelected ? const Color(0xFF059669) : const Color(0xFFE2E8F0),
                              width: isSelected ? 2.0 : 1.0,
                            ),
                            boxShadow: [
                              BoxShadow(
                                color: isSelected ? const Color(0xFF059669).withOpacity(0.08) : const Color(0x04000000),
                                blurRadius: 8,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              CircleAvatar(
                                radius: 24,
                                backgroundColor: isSelected ? const Color(0xFFD1FAE5) : const Color(0xFFF1F5F9),
                                child: Text(
                                  name.isNotEmpty ? name[0].toUpperCase() : 'F',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 18,
                                    fontWeight: FontWeight.w700,
                                    color: isSelected ? const Color(0xFF059669) : const Color(0xFF475569),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 14),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      name,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF0F172A),
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Row(
                                      children: [
                                        Text(
                                          rel,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 13,
                                            color: const Color(0xFF64748B),
                                          ),
                                        ),
                                        if (isDep) ...[
                                          const SizedBox(width: 6),
                                          Container(
                                            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFFEFF6FF),
                                              borderRadius: BorderRadius.circular(4),
                                            ),
                                            child: Text(
                                              'DEPENDENT',
                                              style: GoogleFonts.plusJakartaSans(
                                                fontSize: 10,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF2563EB),
                                              ),
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ],
                                ),
                              ),
                              Icon(
                                isSelected ? Icons.radio_button_checked : Icons.radio_button_unchecked,
                                color: isSelected ? const Color(0xFF059669) : const Color(0xFFCBD5E1),
                                size: 22,
                              ),
                            ],
                          ),
                        ),
                      );
                    },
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
                        'Back',
                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    flex: 2,
                    child: ElevatedButton.icon(
                      onPressed: (_isSaving || _selectedMember == null) ? null : _handleConfirmAndSave,
                      icon: _isSaving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                            )
                          : const Icon(Icons.check, size: 18),
                      label: Text(
                        _isSaving ? 'Saving...' : 'Save for Member',
                        style: GoogleFonts.plusJakartaSans(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF059669),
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
      ),
    );
  }
}
