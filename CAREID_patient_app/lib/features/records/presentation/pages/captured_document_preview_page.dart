import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:care_id_patient_app/core/routing/app_routes.dart';
import 'package:care_id_patient_app/core/theme/app_colors.dart';
import 'package:care_id_patient_app/core/utils/document_capture_session_manager.dart';
import 'package:care_id_patient_app/core/utils/document_picker_helper.dart';

/// Screen for displaying the captured photo immediately after camera capture.
/// Ensures the user explicitly reviews, confirms orientation, retakes, or proceeds.
class CapturedDocumentPreviewPage extends StatefulWidget {
  final Uint8List? imageBytes;
  final String? filename;
  final String? mimeType;
  final String category;
  final String? subcategory;

  const CapturedDocumentPreviewPage({
    super.key,
    this.imageBytes,
    this.filename,
    this.mimeType,
    this.category = 'GENERAL_MEDICAL',
    this.subcategory,
  });

  @override
  State<CapturedDocumentPreviewPage> createState() => _CapturedDocumentPreviewPageState();
}

class _CapturedDocumentPreviewPageState extends State<CapturedDocumentPreviewPage> {
  Uint8List? _bytes;
  String? _filename;
  String? _mimeType;
  String _category = 'GENERAL_MEDICAL';
  String? _subcategory;
  String? _petCategory;
  bool _fromOnboarding = false;
  bool _isLoading = true;
  String? _recipientType;
  String? _familyMemberId;
  String? _memberName;
  String? _relationship;
  String? _photoUrl;
  bool _lockOwner = false;
  bool _returnToFamilySharedRecords = false;

  @override
  void initState() {
    super.initState();
    _bytes = widget.imageBytes;
    _filename = widget.filename;
    _mimeType = widget.mimeType;
    _category = widget.category;
    _subcategory = widget.subcategory;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_bytes == null) {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Map) {
        if (args['imageBytes'] is Uint8List) {
          _bytes = args['imageBytes'] as Uint8List;
        } else if (args['fileBytes'] is Uint8List) {
          _bytes = args['fileBytes'] as Uint8List;
        }
        _filename = args['filename'] as String? ?? 'captured_document.jpg';
        _mimeType = args['mimeType'] as String? ?? 'image/jpeg';
        _category = args['category'] as String? ?? 'GENERAL_MEDICAL';
        _subcategory = args['subcategory'] as String? ?? args['subCategory'] as String?;
        _petCategory = args['petCategory'] as String?;
        _fromOnboarding = args['fromOnboarding'] == true;
        _recipientType = args['recipientType']?.toString();
        _familyMemberId = args['familyMemberId']?.toString();
        _memberName = args['memberName']?.toString();
        _relationship = args['relationship']?.toString();
        _photoUrl = args['photoUrl']?.toString();
        _lockOwner = args['lockOwner'] == true;
        _returnToFamilySharedRecords = args['returnToFamilySharedRecords'] == true;
      }
    }

    if (_bytes != null) {
      setState(() {
        _isLoading = false;
      });
    } else {
      _tryRestoreFromSession();
    }
  }

  Future<void> _tryRestoreFromSession() async {
    final session = await DocumentCaptureSessionManager.instance.checkAndRestoreSession();
    if (session != null && session['imageBytes'] is Uint8List) {
      setState(() {
        _bytes = session['imageBytes'] as Uint8List;
        _category = session['category'] as String? ?? _category;
        _subcategory = session['subcategory'] as String? ?? _subcategory;
        _filename = 'restored_capture.jpg';
        _mimeType = 'image/jpeg';
        _isLoading = false;
      });
    } else {
      setState(() {
        _isLoading = false;
      });
    }
  }

  Future<void> _onRetake() async {
    final result = await DocumentPickerHelper.instance.captureFromCamera();
    if (!mounted || result.isCancelled || result.document == null) return;

    final doc = result.document!;
    setState(() {
      _bytes = doc.bytes;
      _filename = doc.name;
      _mimeType = doc.mimeType;
    });

    await DocumentCaptureSessionManager.instance.savePendingSession(
      category: _category,
      subcategory: _subcategory,
      imageBytes: doc.bytes,
    );
  }

  Future<void> _onConfirmUse() async {
    if (_bytes == null) return;
    await DocumentCaptureSessionManager.instance.clearSession();

    if (!mounted) return;

    final cat = _category.toUpperCase().trim();
    if (cat == 'INSURANCE' || cat == 'INSURANCE_CARD') {
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.insuranceOcrProcessing,
        arguments: {
          'fileBytes': _bytes,
          'filename': _filename ?? 'insurance_card.jpg',
          'mimeType': _mimeType ?? 'image/jpeg',
          'isDirectScan': true,
          if (_fromOnboarding) 'fromOnboarding': true,
        },
      );
    } else {
      Navigator.of(context).pushReplacementNamed(
        AppRoutes.ocrProcessingReport,
        arguments: {
          'fileBytes': _bytes,
          'filename': _filename ?? 'medical_document.jpg',
          'mimeType': _mimeType ?? 'image/jpeg',
          'category': _category,
          'subCategory': _subcategory,
          if (_petCategory != null && _petCategory!.trim().isNotEmpty) 'petCategory': _petCategory,
          if (_recipientType != null && _recipientType!.trim().isNotEmpty) 'recipientType': _recipientType,
          if (_familyMemberId != null && _familyMemberId!.trim().isNotEmpty) 'familyMemberId': _familyMemberId,
          if (_memberName != null && _memberName!.trim().isNotEmpty) 'memberName': _memberName,
          if (_relationship != null && _relationship!.trim().isNotEmpty) 'relationship': _relationship,
          if (_photoUrl != null && _photoUrl!.trim().isNotEmpty) 'photoUrl': _photoUrl,
          if (_lockOwner) 'lockOwner': true,
          if (_returnToFamilySharedRecords) 'returnToFamilySharedRecords': true,
          'isDirectScan': true,
        },
      );
    }
  }

  Future<void> _onCancel() async {
    await DocumentCaptureSessionManager.instance.clearSession();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF0F172A),
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text(
          'Document Preview',
          style: GoogleFonts.plusJakartaSans(
            color: Colors.white,
            fontWeight: FontWeight.w600,
            fontSize: 18,
          ),
        ),
        leading: IconButton(
          icon: const Icon(Icons.close, color: Colors.white),
          onPressed: _onCancel,
        ),
      ),
      body: SafeArea(
        child: _isLoading
            ? const Center(child: CircularProgressIndicator(color: AppColors.primary))
            : _bytes == null || _bytes!.isEmpty
                ? Center(
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        const Icon(Icons.broken_image_outlined, size: 64, color: Colors.white38),
                        const SizedBox(height: 16),
                        Text(
                          'No photo found to preview',
                          style: GoogleFonts.plusJakartaSans(color: Colors.white70, fontSize: 16),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton.icon(
                          onPressed: _onRetake,
                          icon: const Icon(Icons.camera_alt),
                          label: const Text('Capture Photo'),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            foregroundColor: Colors.white,
                            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 12),
                          ),
                        ),
                      ],
                    ),
                  )
                : Column(
                    children: [
                      // Document Image Viewport
                      Expanded(
                        child: Container(
                          margin: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: Colors.white24, width: 2),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withOpacity(0.4),
                                blurRadius: 12,
                                offset: const Offset(0, 4),
                              ),
                            ],
                          ),
                          clipBehavior: Clip.antiAlias,
                          child: InteractiveViewer(
                            panEnabled: true,
                            minScale: 0.8,
                            maxScale: 3.0,
                            child: Center(
                              child: Image.memory(
                                _bytes!,
                                fit: BoxFit.contain,
                              ),
                            ),
                          ),
                        ),
                      ),

                      // Information Pill
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                        decoration: BoxDecoration(
                          color: Colors.white.withOpacity(0.08),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(Icons.check_circle_outline, color: Color(0xFF75F2FE), size: 16),
                            const SizedBox(width: 8),
                            Text(
                              'Verify document edges and clarity before AI processing',
                              style: GoogleFonts.plusJakartaSans(
                                color: const Color(0xFFCBC4D4),
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(height: 16),

                      // Action Controls
                      Container(
                        padding: const EdgeInsets.all(20),
                        decoration: BoxDecoration(
                          color: const Color(0xFF1E293B),
                          borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withOpacity(0.3),
                              blurRadius: 10,
                              offset: const Offset(0, -3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            // Retake Button
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: _onRetake,
                                icon: const Icon(Icons.refresh, size: 20),
                                label: Text(
                                  'Retake',
                                  style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600),
                                ),
                                style: OutlinedButton.styleFrom(
                                  foregroundColor: Colors.white,
                                  side: const BorderSide(color: Colors.white38),
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(width: 16),

                            // Use This Photo Button
                            Expanded(
                              flex: 2,
                              child: ElevatedButton.icon(
                                onPressed: _onConfirmUse,
                                icon: const Icon(Icons.document_scanner, size: 20),
                                label: Text(
                                  'Use This Photo',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontWeight: FontWeight.w700,
                                    fontSize: 15,
                                  ),
                                ),
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: const Color(0xFF0284C7),
                                  foregroundColor: Colors.white,
                                  padding: const EdgeInsets.symmetric(vertical: 14),
                                  elevation: 2,
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
      ),
    );
  }
}
