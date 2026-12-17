import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/utils/document_picker_helper.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/family_service.dart';

/// Page 40: Add Family Member - Form (Figma node 20:22023)
/// Exact implementation matching Figma node 20:22023
class AddFamilyMemberFormPage extends StatefulWidget {
  const AddFamilyMemberFormPage({super.key});

  @override
  State<AddFamilyMemberFormPage> createState() => _AddFamilyMemberFormPageState();
}

class _AddFamilyMemberFormPageState extends State<AddFamilyMemberFormPage> {
  final _fullNameController = TextEditingController();
  final _dobController = TextEditingController();
  final _ssnController = TextEditingController();
  final _phoneController = TextEditingController();
  final _notesController = TextEditingController();

  String _selectedRelationship = 'Child / Minor';
  String? _uploadedFileName;
  int? _uploadedFileSize;
  Uint8List? _uploadedFileBytes;
  String? _uploadedFileMime;
  String? _photoName;
  Uint8List? _photoBytes;
  String? _photoMime;
  bool _initializedFromArgs = false;
  bool _isPickingSupportingDocument = false;
  bool _isPickingPhoto = false;

  final List<String> _relationshipOptions = [
    'Child / Minor',
    'Parent / Elder',
    'Spouse / Partner',
    'Sibling',
    'Other Dependent',
  ];

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initializedFromArgs) {
      _initializedFromArgs = true;
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map<String, dynamic>) {
        if (args['name'] != null) _fullNameController.text = args['name'].toString();
        if (args['dob'] != null) _dobController.text = args['dob'].toString();
        if (args['ssn'] != null) _ssnController.text = args['ssn'].toString();
        if (args['phone'] != null) _phoneController.text = args['phone'].toString();
        if (args['notes'] != null) _notesController.text = args['notes'].toString();
        if (args['relationship'] != null && _relationshipOptions.contains(args['relationship'])) {
          _selectedRelationship = args['relationship'].toString();
        }
        if (args['document'] != null) _uploadedFileName = args['document'].toString();
        if (args['documentSize'] is int) _uploadedFileSize = args['documentSize'] as int;
        if (args['documentBytes'] is Uint8List) _uploadedFileBytes = args['documentBytes'] as Uint8List;
        if (args['documentMime'] != null) _uploadedFileMime = args['documentMime'].toString();
        if (args['photoName'] != null) _photoName = args['photoName'].toString();
        if (args['photoBytes'] is Uint8List) _photoBytes = args['photoBytes'] as Uint8List;
        if (args['photoMime'] != null) _photoMime = args['photoMime'].toString();
      }
    }
  }

  @override
  void dispose() {
    _fullNameController.dispose();
    _dobController.dispose();
    _ssnController.dispose();
    _phoneController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _showProfilePhotoOptions() {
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
                _pickProfilePhoto(fromCamera: false);
              },
            ),
            ListTile(
              leading: const Icon(Icons.camera_alt_outlined, color: Color(0xFF28006D)),
              title: const Text('Take Photo'),
              onTap: () {
                Navigator.of(ctx).pop();
                _pickProfilePhoto(fromCamera: true);
              },
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _pickProfilePhoto({required bool fromCamera}) async {
    if (_isPickingPhoto) return;
    setState(() => _isPickingPhoto = true);
    try {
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
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(result.errorMessage!),
            backgroundColor: const Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      final doc = result.document;
      if (doc == null) return;
      final mime = FamilyService.normalizePhotoMime(doc.mimeType, doc.name);
      if (mime == null) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Unsupported image format. Please select a JPG, PNG, or WebP file.'),
            backgroundColor: Color(0xFFBA1A1A),
            behavior: SnackBarBehavior.floating,
          ),
        );
        return;
      }
      setState(() {
        _photoBytes = doc.bytes;
        _photoName = doc.name;
        _photoMime = mime;
      });
    } finally {
      if (mounted) setState(() => _isPickingPhoto = false);
    }
  }

  Future<void> _pickSupportingDocument() async {
    if (_isPickingSupportingDocument) return;
    setState(() => _isPickingSupportingDocument = true);
    try {
    final result = await DocumentPickerHelper.instance.pickDocument(
      maxSizeBytes: 5 * 1024 * 1024, // 5 MB maximum
      allowedExtensions: ['pdf', 'png', 'jpg', 'jpeg', 'webp'],
    );

    if (!mounted || result.isCancelled) return;

    if (result.errorMessage != null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            result.errorMessage!,
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (result.document != null) {
      if (!mounted) return;
      setState(() {
        _uploadedFileName = result.document!.name;
        _uploadedFileSize = result.document!.size;
        _uploadedFileBytes = result.document!.bytes;
        _uploadedFileMime = result.document!.mimeType;
      });

      if (!mounted) return;
      final sizeFormatted = result.document!.size > 1024 * 1024
          ? '${(result.document!.size / (1024 * 1024)).toStringAsFixed(2)} MB'
          : '${(result.document!.size / 1024).toStringAsFixed(1)} KB';

      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Attached ${result.document!.name} ($sizeFormatted)',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFF006971),
          behavior: SnackBarBehavior.floating,
        ),
      );
    }
    } finally {
      if (mounted) setState(() => _isPickingSupportingDocument = false);
    }
  }

  void _removeSupportingDocument() {
    setState(() {
      _uploadedFileName = null;
      _uploadedFileSize = null;
      _uploadedFileBytes = null;
      _uploadedFileMime = null;
    });
  }

  void _onContinue() {
    final name = _fullNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Please enter the family member\'s full name',
            style: GoogleFonts.plusJakartaSans(fontSize: 13, fontWeight: FontWeight.w500),
          ),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    final args = ModalRoute.of(context)?.settings.arguments;
    final int originTabIndex = (args is Map && args['originTabIndex'] is int)
        ? args['originTabIndex'] as int
        : 2;

    final data = {
      'originTabIndex': originTabIndex,
      'name': name,
      'dob': _dobController.text.trim(),
      'ssn': _ssnController.text.trim(),
      'relationship': _selectedRelationship,
      'phone': _phoneController.text.trim(),
      'notes': _notesController.text.trim(),
      'document': _uploadedFileName,
      'documentSize': _uploadedFileSize,
      'documentBytes': _uploadedFileBytes,
      'documentMime': _uploadedFileMime,
      'photoName': _photoName,
      'photoBytes': _photoBytes,
      'photoMime': _photoMime,
    };

    Navigator.of(context).pushNamed(
      AppRoutes.addFamilyMemberAccess,
      arguments: data,
    );
  }

  @override
  Widget build(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    final int originTabIndex = (args is Map && args['originTabIndex'] is int)
        ? args['originTabIndex'] as int
        : 2;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Progress Indicator (Step 1 of 3)
            _buildProgressIndicator(),

            const SizedBox(height: 24),

            // Section: Personal Information (Identity)
            _buildIdentityCard(context),

            const SizedBox(height: 16),

            // Section: Contact & Notes
            _buildContactNotesCard(context),

            const SizedBox(height: 16),

            // Section: Document Upload
            _buildDocumentUploadCard(),

            const SizedBox(height: 24),

            // Action Button (Continue) & Legal Notice
            _buildActionButton(),

            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: CareIDBottomNavBar(currentIndex: originTabIndex),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FF),
          border: Border(
            bottom: BorderSide(
              color: Colors.black.withValues(alpha: 0.05),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12),
            child: Row(
              children: [
                InkWell(
                  onTap: () => Navigator.of(context).pop(),
                  borderRadius: BorderRadius.circular(9999),
                  child: const Padding(
                    padding: EdgeInsets.all(6),
                    child: Icon(
                      Icons.arrow_back_ios_new,
                      size: 18,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ),
                const SizedBox(width: 4),
                Expanded(
                  child: Row(
                    children: [
                      Flexible(
                        child: Text(
                          'Add Family Member',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF28006D),
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Image.asset(
                        'assets/images/card_id_badge.png',
                        height: 18,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                GestureDetector(
                  onTap: () => Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFFE8DDFF), width: 2),
                    ),
                    child: ClipOval(
                      child: ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) => CareIDAvatarImage(
                          avatarUrl: DemoPatientProfileStore
                              .instance
                              .currentProfile
                              .avatarAsset,
                          width: 34,
                          height: 34,
                          fit: BoxFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildProgressIndicator() {
    return Column(
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Expanded(
              child: Text(
                'Personal Details',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Text(
              'Step 1 of 3',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: const Color(0xFF7A7583),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          height: 8,
          width: double.infinity,
          decoration: BoxDecoration(
            color: const Color(0xFFD3E4FE),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Align(
            alignment: Alignment.centerLeft,
            child: FractionallySizedBox(
              widthFactor: 0.333,
              child: Container(
                decoration: BoxDecoration(
                  color: const Color(0xFF006971),
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildIdentityCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.badge_outlined, size: 20, color: Color(0xFF0B1C30)),
              const SizedBox(width: 8),
              Text(
                'Identity',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Optional Profile Photo Picker
          Row(
            children: [
              ClipOval(
                child: _photoBytes != null
                    ? Image.memory(
                        _photoBytes!,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                      )
                    : Container(
                        width: 64,
                        height: 64,
                        color: const Color(0xFFDCE9FF),
                        alignment: Alignment.center,
                        child: const Icon(
                          Icons.person_outline_rounded,
                          size: 32,
                          color: Color(0xFF28006D),
                        ),
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Profile Photo (Optional)',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: _isPickingPhoto ? null : _showProfilePhotoOptions,
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            minimumSize: Size.zero,
                          ),
                          child: Text(_photoBytes == null ? 'Add Photo' : 'Change Photo'),
                        ),
                        if (_photoBytes != null)
                          TextButton(
                            onPressed: () => setState(() {
                              _photoBytes = null;
                              _photoName = null;
                              _photoMime = null;
                            }),
                            child: const Text(
                              'Remove',
                              style: TextStyle(color: Color(0xFFBA1A1A)),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Full Name
          Text(
            'Full Name',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 6),
          _buildTextField(
            controller: _fullNameController,
            hint: 'Legal full name',
          ),

          const SizedBox(height: 16),

          // Row: DOB + SSN
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Date of Birth',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildTextField(
                      controller: _dobController,
                      hint: 'mm / dd / yyyy',
                      suffixIcon: const Icon(Icons.calendar_today_outlined,
                          size: 18, color: Color(0xFF494552)),
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: context,
                          initialDate: DateTime(2018, 5, 14),
                          firstDate: DateTime(1920),
                          lastDate: DateTime.now(),
                        );
                        if (picked != null) {
                          _dobController.text =
                              '${picked.month.toString().padLeft(2, '0')}/${picked.day.toString().padLeft(2, '0')}/${picked.year}';
                        }
                      },
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'SSN (Last 4)',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    const SizedBox(height: 6),
                    _buildTextField(
                      controller: _ssnController,
                      hint: '••••',
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Relationship Dropdown
          Text(
            'Relationship',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBC4D4)),
            ),
            child: DropdownButtonHideUnderline(
              child: DropdownButton<String>(
                value: _selectedRelationship,
                isExpanded: true,
                icon: const Icon(Icons.keyboard_arrow_down, color: Color(0xFF494552)),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF0B1C30),
                ),
                items: _relationshipOptions.map((rel) {
                  return DropdownMenuItem<String>(
                    value: rel,
                    child: Text(rel),
                  );
                }).toList(),
                onChanged: (val) {
                  if (val != null) setState(() => _selectedRelationship = val);
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildContactNotesCard(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.8),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.3)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Emergency Contact',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 6),
          _buildTextField(
            controller: _phoneController,
            hint: 'Phone number',
            prefixIcon: const Icon(Icons.phone_outlined, size: 20, color: Color(0xFF494552)),
            keyboardType: TextInputType.phone,
          ),

          const SizedBox(height: 16),

          Text(
            'Medical Notes',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 6),
          Container(
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBC4D4)),
            ),
            child: TextField(
              controller: _notesController,
              maxLines: 3,
              style: GoogleFonts.plusJakartaSans(fontSize: 14, color: const Color(0xFF0B1C30)),
              decoration: InputDecoration(
                hintText: 'Known allergies, conditions, or surgical history...',
                hintStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF6B7280),
                ),
                contentPadding: const EdgeInsets.all(14),
                border: InputBorder.none,
                suffixIcon: IconButton(
                  icon: const Icon(Icons.mic_none_rounded, color: Color(0xFF006971)),
                  onPressed: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text('Voice input listening...',
                            style: GoogleFonts.plusJakartaSans(fontSize: 13)),
                        behavior: SnackBarBehavior.floating,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDocumentUploadCard() {
    final bool hasDoc = _uploadedFileName != null;
    final int sizeBytes = _uploadedFileSize ?? 0;
    final String sizeFormatted = sizeBytes > 1024 * 1024
        ? '${(sizeBytes / (1024 * 1024)).toStringAsFixed(2)} MB'
        : (sizeBytes > 0 ? '${(sizeBytes / 1024).toStringAsFixed(1)} KB' : 'PDF / Image');

    final bool isPdf = (_uploadedFileName ?? '').toLowerCase().endsWith('.pdf');

    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: hasDoc
            ? const Color(0xFFF0FDF4)
            : const Color(0xFFEFF4FF).withValues(alpha: 0.5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: hasDoc ? const Color(0xFF86EFAC) : const Color(0xFFCBC4D4).withValues(alpha: 0.5),
          style: BorderStyle.solid,
          width: 1.5,
        ),
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        children: [
          Container(
            width: 48,
            height: 48,
            decoration: BoxDecoration(
              color: hasDoc ? const Color(0xFFDCFCE7) : const Color(0xFFE5EEFF),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                hasDoc
                    ? (isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded)
                    : Icons.upload_file_rounded,
                color: hasDoc ? const Color(0xFF16A34A) : const Color(0xFF28006D),
                size: 24,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            hasDoc ? 'Supporting Document Attached' : 'Supporting Documents',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF0B1C30),
            ),
          ),
          const SizedBox(height: 4),
          if (!hasDoc)
            Text(
              'Upload birth certificate or legal\nguardianship papers (Max 5MB)',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFF494552),
                height: 1.4,
              ),
            )
          else ...[
            Text(
              _uploadedFileName!,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF16A34A),
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
            const SizedBox(height: 2),
            Text(
              sizeFormatted,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                color: const Color(0xFF494552),
              ),
            ),
          ],
          const SizedBox(height: 14),
          if (!hasDoc)
            ElevatedButton.icon(
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFD3E4FE),
                foregroundColor: const Color(0xFF006971),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                elevation: 0,
                padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              ),
              onPressed: _isPickingSupportingDocument ? null : _pickSupportingDocument,
              icon: const Icon(Icons.file_upload_outlined, size: 18),
              label: Text(
                'Browse Files',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          else
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFF006971)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                  onPressed: _isPickingSupportingDocument ? null : _pickSupportingDocument,
                  icon: const Icon(Icons.refresh_rounded, size: 16, color: Color(0xFF006971)),
                  label: Text(
                    'Replace',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF006971),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: Color(0xFFBA1A1A)),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                  ),
                  onPressed: _removeSupportingDocument,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16, color: Color(0xFFBA1A1A)),
                  label: Text(
                    'Remove',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFFBA1A1A),
                    ),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _buildActionButton() {
    return Column(
      children: [
        Container(
          width: double.infinity,
          height: 56,
          decoration: BoxDecoration(
            gradient: const LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
            ),
            borderRadius: BorderRadius.circular(9999),
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF5B14B8).withValues(alpha: 0.3),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: Colors.transparent,
              shadowColor: Colors.transparent,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
            ),
            onPressed: _onContinue,
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(
                  'Continue',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(Icons.arrow_forward_ios_rounded, size: 14, color: Colors.white),
              ],
            ),
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'By continuing, you confirm that you have the legal right to manage this individual\'s health data.',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            color: const Color(0xFF494552),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  Widget _buildTextField({
    required TextEditingController controller,
    required String hint,
    Widget? prefixIcon,
    Widget? suffixIcon,
    TextInputType? keyboardType,
    VoidCallback? onTap,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBC4D4)),
      ),
      child: TextField(
        controller: controller,
        keyboardType: keyboardType,
        readOnly: onTap != null,
        onTap: onTap,
        style: GoogleFonts.plusJakartaSans(fontSize: 15, color: const Color(0xFF0B1C30)),
        decoration: InputDecoration(
          hintText: hint,
          hintStyle: GoogleFonts.plusJakartaSans(fontSize: 15, color: const Color(0xFF6B7280)),
          prefixIcon: prefixIcon,
          suffixIcon: suffixIcon,
          contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
          border: InputBorder.none,
        ),
      ),
    );
  }
}
