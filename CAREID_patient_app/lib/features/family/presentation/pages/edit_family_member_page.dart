import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../../core/utils/document_picker_helper.dart';
import '../../data/family_service.dart';
import '../widgets/family_member_avatar.dart';

class EditFamilyMemberPage extends StatefulWidget {
  final Map<String, dynamic>? initialMember;

  const EditFamilyMemberPage({super.key, this.initialMember});

  @override
  State<EditFamilyMemberPage> createState() => _EditFamilyMemberPageState();
}

class _EditFamilyMemberPageState extends State<EditFamilyMemberPage> {
  final _fullNameController = TextEditingController();
  final _dobController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();

  DateTime? _selectedDob;
  String _relationship = 'Child / Minor';
  String? _memberId;
  String? _photoUrl;
  bool _initialized = false;
  bool _isSavingDetails = false;
  bool _isPhotoMutating = false;
  String? _photoStatusMessage;

  static const List<String> _relationshipOptions = [
    'Child / Minor',
    'Parent / Elder',
    'Spouse / Partner',
    'Sibling',
    'Other Dependent',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final args = widget.initialMember ??
          (ModalRoute.of(context)?.settings.arguments is Map
              ? Map<String, dynamic>.from(ModalRoute.of(context)!.settings.arguments as Map)
              : <String, dynamic>{});
      _applyMemberData(args);
      if (_memberId != null && _memberId!.isNotEmpty) {
        _refreshMemberFromBackend();
      }
    }
  }

  void _applyMemberData(Map<String, dynamic> m) {
    _memberId = (m['familyMemberId'] ?? m['id'])?.toString();
    _fullNameController.text = (m['fullName'] ?? m['name'] ?? '').toString();
    _phoneController.text = (m['phone'] ?? '').toString();
    _notesController.text = (m['notes'] ?? '').toString();
    _applyDobValue(m['dateOfBirth']?.toString());
    final rel = (m['relationship'] ?? m['relation'] ?? '').toString();
    if (_relationshipOptions.contains(rel)) {
      _relationship = rel;
    } else if (rel.isNotEmpty) {
      _relationship = rel;
    }
    final rawPhoto = m['photoUrl']?.toString().trim();
    _photoUrl = (rawPhoto != null && rawPhoto.isNotEmpty) ? rawPhoto : null;
  }

  void _applyDobValue(String? raw) {
    final trimmed = raw?.trim() ?? '';
    if (trimmed.isEmpty) return;
    final parsed = DateTime.tryParse(trimmed);
    if (parsed != null && !parsed.isAfter(DateTime.now())) {
      _selectedDob = DateTime(parsed.year, parsed.month, parsed.day);
      _dobController.text =
          '${parsed.year.toString().padLeft(4, '0')}-${parsed.month.toString().padLeft(2, '0')}-${parsed.day.toString().padLeft(2, '0')}';
    }
  }

  Future<void> _pickDateOfBirth() async {
    final now = DateTime.now();
    final initial = _selectedDob ?? DateTime(now.year - 30, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: initial.isAfter(now) ? now : initial,
      firstDate: DateTime(1900),
      lastDate: now,
    );
    if (picked != null && mounted) {
      setState(() {
        _selectedDob = DateTime(picked.year, picked.month, picked.day);
        _dobController.text =
            '${picked.year.toString().padLeft(4, '0')}-${picked.month.toString().padLeft(2, '0')}-${picked.day.toString().padLeft(2, '0')}';
      });
    }
  }

  Future<void> _refreshMemberFromBackend() async {
    final id = _memberId;
    if (id == null || id.isEmpty) return;
    final res = await FamilyService.instance.getMemberById(id);
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      setState(() {
        final rawPhoto = res.data!['photoUrl']?.toString().trim();
        _photoUrl = (rawPhoto != null && rawPhoto.isNotEmpty) ? rawPhoto : null;
        if (_fullNameController.text.trim().isEmpty && res.data!['fullName'] != null) {
          _fullNameController.text = res.data!['fullName'].toString();
        }
        if (_phoneController.text.trim().isEmpty && res.data!['phone'] != null) {
          _phoneController.text = res.data!['phone'].toString();
        }
        if (_selectedDob == null && res.data!['dateOfBirth'] != null) {
          _applyDobValue(res.data!['dateOfBirth'].toString());
        }
      });
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _dobController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        content: Text(message, style: GoogleFonts.plusJakartaSans(fontSize: 13)),
        backgroundColor: isError ? const Color(0xFFBA1A1A) : const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _pickAndUploadPhoto({required bool fromCamera}) async {
    final memberId = _memberId;
    if (memberId == null || memberId.isEmpty || _isPhotoMutating) return;

    final result = fromCamera
        ? await DocumentPickerHelper.instance.captureFromCamera(
            maxSizeBytes: FamilyService.maxPhotoBytes,
          )
        : await DocumentPickerHelper.instance.pickDocument(
            maxSizeBytes: FamilyService.maxPhotoBytes,
            allowedExtensions: const ['jpg', 'jpeg', 'png', 'webp'],
          );

    if (!mounted || result.isCancelled) return;
    if (result.errorMessage != null) {
      setState(() => _photoStatusMessage = result.errorMessage);
      _showSnack(result.errorMessage!, isError: true);
      return;
    }

    final doc = result.document;
    if (doc == null) return;

    final mime = FamilyService.normalizePhotoMime(doc.mimeType, doc.name);
    if (mime == null) {
      const msg = 'Unsupported image format. Please choose a JPG, PNG, or WebP file.';
      setState(() => _photoStatusMessage = msg);
      _showSnack(msg, isError: true);
      return;
    }

    // Keep the previous visible photo until the replacement succeeds.
    setState(() {
      _isPhotoMutating = true;
      _photoStatusMessage = null;
    });

    final res = await FamilyService.instance.uploadMemberPhoto(
      memberId,
      fileBytes: doc.bytes,
      filename: doc.name,
      mimeType: mime,
    );

    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      final newUrl = res.data!['photoUrl']?.toString().trim() ??
          '/api/v1/family/members/$memberId/photo';
      setState(() {
        _isPhotoMutating = false;
        _photoUrl = newUrl;
        _photoStatusMessage = null;
      });
      AppDataSyncManager.instance.notifyFamilyUpdated();
      _showSnack('Profile photo updated.');
    } else {
      final err = res.errorMessage ?? 'Failed to upload profile photo.';
      setState(() {
        _isPhotoMutating = false;
        _photoStatusMessage = err;
      });
      _showSnack(err, isError: true);
    }
  }

  Future<void> _removePhoto() async {
    final memberId = _memberId;
    if (memberId == null || memberId.isEmpty || _isPhotoMutating) return;

    setState(() {
      _isPhotoMutating = true;
      _photoStatusMessage = null;
    });

    final res = await FamilyService.instance.deleteMemberPhoto(memberId);
    if (!mounted) return;
    if (res.isSuccess) {
      setState(() {
        _isPhotoMutating = false;
        _photoUrl = null;
        _photoStatusMessage = null;
      });
      AppDataSyncManager.instance.notifyFamilyUpdated();
      _showSnack('Profile photo removed.');
    } else {
      final err = res.errorMessage ?? 'Failed to remove profile photo.';
      setState(() {
        _isPhotoMutating = false;
        _photoStatusMessage = err;
      });
      _showSnack(err, isError: true);
    }
  }

  Future<void> _saveDetails() async {
    final memberId = _memberId;
    if (memberId == null || memberId.isEmpty || _isSavingDetails) return;
    final name = _fullNameController.text.trim();
    if (name.isEmpty) {
      _showSnack('Full name is required.', isError: true);
      return;
    }

    setState(() => _isSavingDetails = true);
    final res = await FamilyService.instance.updateFamilyMember(memberId, {
      'fullName': name,
      'relationship': _relationship,
      if (_dobController.text.trim().isNotEmpty) 'dateOfBirth': _dobController.text.trim(),
      if (_phoneController.text.trim().isNotEmpty) 'phone': _phoneController.text.trim(),
      if (_notesController.text.trim().isNotEmpty) 'notes': _notesController.text.trim(),
    });

    if (!mounted) return;
    setState(() => _isSavingDetails = false);

    if (res.isSuccess) {
      AppDataSyncManager.instance.notifyFamilyUpdated();
      _showSnack('Family member updated.');
      Navigator.of(context).pop({'updated': true, 'photoUrl': _photoUrl});
    } else {
      _showSnack(res.errorMessage ?? 'Failed to update family member.', isError: true);
    }
  }

  void _showPhotoPickerSheet() {
    showModalBottomSheet(
      context: context,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.photo_library_outlined, color: Color(0xFF28006D)),
              title: const Text('Choose from Gallery / Files'),
              subtitle: const Text('JPG, PNG, or WebP (max 5 MiB)'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndUploadPhoto(fromCamera: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF28006D)),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickAndUploadPhoto(fromCamera: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final hasPhoto = _photoUrl != null && _photoUrl!.isNotEmpty;
    return Scaffold(
      backgroundColor: const Color(0xFFF9F9FF),
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded, color: Color(0xFF28006D)),
          onPressed: () => Navigator.of(context).pop({'photoUrl': _photoUrl}),
        ),
        title: Text(
          'Edit Family Member',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(20),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: const Color(0xFFE2E8F0)),
              ),
              child: Column(
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      FamilyMemberAvatar(
                        memberId: _memberId,
                        photoUrl: _photoUrl,
                        size: 96,
                        borderRadius: 48,
                      ),
                      if (_isPhotoMutating)
                        Container(
                          width: 96,
                          height: 96,
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.45),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2.5),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        onPressed: _isPhotoMutating ? null : _showPhotoPickerSheet,
                        icon: const Icon(Icons.photo_camera_outlined, size: 18),
                        label: Text(hasPhoto ? 'Replace Photo' : 'Upload Photo'),
                      ),
                      if (hasPhoto)
                        OutlinedButton.icon(
                          onPressed: _isPhotoMutating ? null : _removePhoto,
                          style: OutlinedButton.styleFrom(
                            foregroundColor: const Color(0xFFBA1A1A),
                            side: const BorderSide(color: Color(0xFFFFDAD6)),
                          ),
                          icon: const Icon(Icons.delete_outline_rounded, size: 18),
                          label: const Text('Remove Photo'),
                        ),
                    ],
                  ),
                  if (_photoStatusMessage != null) ...[
                    const SizedBox(height: 10),
                    Text(
                      _photoStatusMessage!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFFBA1A1A),
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _fullNameController,
              decoration: const InputDecoration(
                labelText: 'Full Name',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 14),
            DropdownButtonFormField<String>(
              value: _relationshipOptions.contains(_relationship) ? _relationship : null,
              decoration: const InputDecoration(
                labelText: 'Relationship',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
              items: _relationshipOptions
                  .map((r) => DropdownMenuItem(value: r, child: Text(r)))
                  .toList(),
              onChanged: (v) {
                if (v != null) setState(() => _relationship = v);
              },
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _dobController,
              readOnly: true,
              onTap: _pickDateOfBirth,
              decoration: const InputDecoration(
                labelText: 'Date of Birth (Optional)',
                hintText: 'YYYY-MM-DD',
                suffixIcon: Icon(Icons.calendar_today_outlined, size: 20),
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _phoneController,
              keyboardType: TextInputType.phone,
              decoration: const InputDecoration(
                labelText: 'Emergency Contact',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: _notesController,
              maxLines: 3,
              decoration: const InputDecoration(
                labelText: 'Medical Notes',
                border: OutlineInputBorder(),
                filled: true,
                fillColor: Colors.white,
              ),
            ),
            const SizedBox(height: 22),
            ElevatedButton(
              onPressed: _isSavingDetails ? null : _saveDetails,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFF28006D),
                foregroundColor: Colors.white,
                minimumSize: const Size(double.infinity, 52),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
              ),
              child: _isSavingDetails
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
                    )
                  : const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}
