import 'dart:ui';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../models/record_detail_data.dart';
import '../utils/ocr_document_formatter.dart';
import '../widgets/authenticated_attachment_preview.dart';
import '../widgets/structured_clinical_notes_view.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';

/// Page 28: Dental Record Detail
/// Figma node: 20:25653 (Framed as "Care ID - Dental Record Detail")
/// Canvas: Careid patient app (x: 12814, y: 0, width: 390, height: 862)
///
/// Features:
/// - Fixed Frosted Top App Bar ("Record Details", CareID logo, profile avatar)
/// - End-to-End Encrypted Verification Strip (ID: #VIS-512-094)
/// - Hero Panoramic X-Ray Document Card (high-res image preview, fullscreen expander, OCT export badge)
/// - 4 Quick Action Buttons (Share Record, Download PDF, Print, Favorite)
/// - Attending Provider Section (Dr. Michael Vance, DDS, Dental Care Specialists, Suite 210)
/// - Clinical Details Section (Record Type, Service Date, Patient Sarah Jenkins, Diagnosis)
/// - Attachments Section (Dental X-Ray Observations.pdf, Dental X-Ray.jpg)
/// - Doctor's Observations card
/// - Docked unified CareID Bottom Navigation Bar
class DentalRecordDetailPage extends StatefulWidget {
  final RecordDetailData? recordData;

  const DentalRecordDetailPage({super.key, this.recordData});

  @override
  State<DentalRecordDetailPage> createState() => _DentalRecordDetailPageState();
}

class _DentalRecordDetailPageState extends State<DentalRecordDetailPage> {
  bool _isFavorite = false;
  RecordDetailData? _fetchedRecord;

  @override
  void initState() {
    super.initState();
    _loadLiveRecordIfNeeded();
  }

  void _loadLiveRecordIfNeeded() async {
    if (widget.recordData == null) {
      try {
        final res = await HealthRecordsService.instance.getDentalRecords();
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          if (mounted) {
            setState(() {
              _fetchedRecord = res.data!.first;
            });
          }
        }
      } catch (_) {}
    }
  }

  RecordDetailData get _data {
    if (widget.recordData != null) return widget.recordData!;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is RecordDetailData) return args;
    if (_fetchedRecord != null) return _fetchedRecord!;
    return RecordDetailData.dentalXRay();
  }

  void _openDocument(dynamic attOrTitle) {
    if (attOrTitle is RecordAttachment) {
      Navigator.of(context).pushNamed(
        AppRoutes.documentViewer,
        arguments: {
          'title': attOrTitle.name,
          'filename': attOrTitle.filename ?? attOrTitle.name,
          'attachmentId': attOrTitle.id,
          'fileUrl': attOrTitle.fileUrl,
          'mimeType': attOrTitle.mimeType,
          'recordId': _data.id,
          'category': _data.category,
        },
      );
    } else {
      final nameStr = attOrTitle?.toString() ?? 'Document.pdf';
      RecordAttachment? matched;
      for (final att in _data.attachments) {
        if (att.name == nameStr || att.filename == nameStr) {
          matched = att;
          break;
        }
      }
      if (matched != null) {
        _openDocument(matched);
      } else {
        Navigator.of(context).pushNamed(
          AppRoutes.documentViewer,
          arguments: {
            'title': nameStr,
            'filename': nameStr,
            'fileUrl': _data.attachments.isNotEmpty ? _data.attachments.first.fileUrl : null,
            'mimeType': _data.attachments.isNotEmpty ? _data.attachments.first.mimeType : null,
            'recordId': _data.id,
            'category': _data.category,
          },
        );
      }
    }
  }

  Future<List<int>?> _resolveDocumentBytes() async {
    if (_data.category == 'Prescription' && _data.id.isNotEmpty && _data.id.length > 5) {
      final rxRes = await HealthRecordsService.instance.exportPrescriptionPdf(_data.id);
      if (rxRes.isSuccess && rxRes.data != null && rxRes.data!.isNotEmpty) {
        return rxRes.data;
      }
    }
    if (_data.attachments.isNotEmpty) {
      final att = _data.attachments.first;
      final pathOrName = att.fileUrl ?? att.filename ?? att.name;
      if (pathOrName.isNotEmpty) {
        final res = await HealthRecordsService.instance.downloadAttachmentBytes(pathOrName);
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          return res.data;
        }
      }
    }
    if (_data.id.isNotEmpty && _data.id.length > 5) {
      final expRes = await HealthRecordsService.instance.exportRecordsPdf(recordId: _data.id);
      if (expRes.isSuccess && expRes.data != null && expRes.data!.isNotEmpty) {
        return expRes.data;
      }
    }
    return null;
  }

  Future<void> _shareRecordFile() async {
    try {
      _showActionFeedback('Preparing document for sharing...');
      final bytes = await _resolveDocumentBytes();
      if (bytes == null || bytes.isEmpty) {
        _showActionFeedback('Document content could not be retrieved.');
        return;
      }
      final tempDir = await getTemporaryDirectory();
      final filename = _data.attachments.isNotEmpty
          ? _data.attachments.first.name
          : '${_data.title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}.pdf';
      final tempFile = File('${tempDir.path}/$filename');
      await tempFile.writeAsBytes(bytes);

      final mime = _data.attachments.isNotEmpty
          ? (_data.attachments.first.mimeType ?? (filename.endsWith('.pdf') ? 'application/pdf' : 'image/png'))
          : 'application/pdf';

      await Share.shareXFiles(
        [XFile(tempFile.path, mimeType: mime, name: filename)],
        subject: 'CareID Health Record - ${_data.title}',
        text: 'CareID Health Record: ${_data.title}',
      );
    } catch (e) {
      _showActionFeedback('Share failed: $e');
    }
  }

  Future<void> _downloadPdf() async {
    try {
      final firstAtt = _data.attachments.isNotEmpty ? _data.attachments.first : null;
      if (firstAtt != null &&
          ((firstAtt.id != null && firstAtt.id!.isNotEmpty) ||
              (firstAtt.fileUrl != null && firstAtt.fileUrl!.isNotEmpty) ||
              (firstAtt.filename != null && firstAtt.filename!.isNotEmpty))) {
        await _downloadAttachment(firstAtt);
        return;
      }
      _showActionFeedback('Generating PDF document...');
      Uint8List? pdfBytes;
      if (firstAtt != null && firstAtt.isPdf) {
        final raw = await _resolveDocumentBytes();
        if (raw != null && raw.isNotEmpty) pdfBytes = Uint8List.fromList(raw);
      } else {
        final raw = await _resolveDocumentBytes();
        if (raw != null && raw.isNotEmpty) {
          final pdf = pw.Document();
          final image = pw.MemoryImage(Uint8List.fromList(raw));
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (pw.Context context) {
                return pw.Center(
                  child: pw.Image(image, fit: pw.BoxFit.contain),
                );
              },
            ),
          );
          pdfBytes = await pdf.save();
        }
      }

      if (pdfBytes == null || pdfBytes.isEmpty) {
        _showActionFeedback('Failed to generate PDF document.');
        return;
      }

      final dir = await getApplicationDocumentsDirectory();
      final safeTitle = _data.title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final savePath = '${dir.path}/${safeTitle}_document.pdf';
      final file = File(savePath);
      await file.writeAsBytes(pdfBytes);

      _showActionFeedback('PDF saved (${(pdfBytes.length / 1024).toStringAsFixed(1)} KB)');
      await OpenFilex.open(file.path);
    } catch (e) {
      _showActionFeedback('Download failed: $e');
    }
  }

  Future<void> _printDocument() async {
    try {
      _showActionFeedback('Opening print interface...');
      Uint8List? printableBytes;
      final firstAtt = _data.attachments.isNotEmpty ? _data.attachments.first : null;
      if (firstAtt != null && firstAtt.isPdf) {
        final raw = await _resolveDocumentBytes();
        if (raw != null && raw.isNotEmpty) printableBytes = Uint8List.fromList(raw);
      } else {
        final raw = await _resolveDocumentBytes();
        if (raw != null && raw.isNotEmpty) {
          final pdf = pw.Document();
          final image = pw.MemoryImage(Uint8List.fromList(raw));
          pdf.addPage(
            pw.Page(
              pageFormat: PdfPageFormat.a4,
              build: (pw.Context context) {
                return pw.Center(
                  child: pw.Image(image, fit: pw.BoxFit.contain),
                );
              },
            ),
          );
          printableBytes = await pdf.save();
        }
      }

      if (printableBytes == null || printableBytes.isEmpty) {
        _showActionFeedback('No printable content found.');
        return;
      }

      await Printing.layoutPdf(
        onLayout: (PdfPageFormat format) async => printableBytes!,
        name: 'CareID_${_data.title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_')}.pdf',
      );
    } catch (e) {
      _showActionFeedback('Print failed: $e');
    }
  }

  Future<void> _downloadAttachment(RecordAttachment att) async {
    try {
      _showActionFeedback('Downloading ${att.name}...');
      final pathOrName = att.fileUrl ?? att.filename ?? att.name;
      final res = await HealthRecordsService.instance.downloadAttachmentBytes(
        pathOrName,
        attachmentId: att.id,
      );
      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final targetFile = File('${dir.path}/${att.name}');
        await targetFile.writeAsBytes(res.data!);
        _showActionFeedback('Saved ${att.name} (${(res.data!.length / 1024).toStringAsFixed(1)} KB)');
        await OpenFilex.open(targetFile.path);
      } else {
        _showActionFeedback('Unable to download attachment.');
      }
    } catch (e) {
      _showActionFeedback('Download failed: $e');
    }
  }

  void _showActionFeedback(String action) {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          action,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Colors.white,
          ),
        ),
        backgroundColor: const Color(0xFF28006D),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          // Scrollable Content
          SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.only(
                top: 72,
                bottom: 24,
                left: 16,
                right: 16,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Security & Verified Verification Strip (Figma node 20:25658 / Target Screenshot 2)
                  _buildSecurityStrip(),

                  const SizedBox(height: 16),

                  // Hero Panoramic X-Ray Document Card (Figma node 20:25667)
                  _buildHeroImageCard(),

                  const SizedBox(height: 16),

                  // 4 Quick Actions Grid (Figma node 20:25697)
                  _buildQuickActionsGrid(),

                  const SizedBox(height: 16),

                  // Attending Provider Section (Figma node 20:25723)
                  _buildProviderSection(),

                  const SizedBox(height: 16),

                  if (_data.category == 'Prescription') ...[
                    _buildDigitalPrescriptionCard(),
                    const SizedBox(height: 16),
                  ] else if (_data.isConsultationRecord) ...[
                    _buildConsultationReportCard(),
                    const SizedBox(height: 16),
                  ],

                  // Clinical Details Section (Figma node 20:25755)
                  _buildClinicalDetailsSection(),

                  const SizedBox(height: 16),

                  // Attachments Section (Figma node 20:25796)
                  _buildAttachmentsSection(),

                  const SizedBox(height: 16),

                  // Extracted Document Text Section (below Attachments)
                  _buildExtractedOcrTextSection(),
                ],
              ),
            ),
          ),

          // Fixed Frosted Top App Bar (Figma node 20:25884)
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),
        ],
      ),

      // Docked unified Bottom Navigation Bar (Tab 1: Records active)
      bottomNavigationBar: const CareIDBottomNavBar(
        currentIndex: 1,
      ),
    );
  }

  /// Top App Bar (Figma node 20:25884)
  Widget _buildTopAppBar() {
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          height: 64 + MediaQuery.of(context).padding.top,
          padding: EdgeInsets.only(
            top: MediaQuery.of(context).padding.top,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: const Color(0xFFCBC4D4).withValues(alpha: 0.25),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 2,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              // Left: Back button + Title
              Expanded(
                child: Row(
                  children: [
                    GestureDetector(
                      key: const Key('dental_record_detail_back_button'),
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 44,
                        height: 44,
                        decoration: const BoxDecoration(
                          color: Colors.transparent,
                          shape: BoxShape.circle,
                        ),
                        child: Center(
                          child: SvgPicture.asset(
                            'assets/icons/qr_preview_back.svg',
                            width: 16,
                            height: 16,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        'Record Details',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/images/card_id_badge.png',
                      height: 20,
                      fit: BoxFit.contain,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),

              // Right: Profile Avatar
              GestureDetector(
                onTap: () {
                  Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub);
                },
                child: Container(
                  width: 40,
                  height: 40,
                  padding: const EdgeInsets.all(2),
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: Colors.white,
                    border: Border.all(
                      color: const Color(0xFF3F1D8B),
                      width: 2,
                    ),
                  ),
                  child: ClipOval(
                    child: ListenableBuilder(
                      listenable: DemoPatientProfileStore.instance,
                      builder: (context, _) => CareIDAvatarImage(
                        avatarUrl: DemoPatientProfileStore
                            .instance
                            .currentProfile
                            .avatarAsset,
                        width: 36,
                        height: 36,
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
    );
  }

  /// Security Verification Strip (Figma node 20:25658)
  Widget _buildSecurityStrip() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: const Color(0xFFEFF4FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) => Wrap(
          spacing: 8,
          runSpacing: 4,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(maxWidth: constraints.maxWidth),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.lock_rounded,
                    size: 15,
                    color: Color(0xFF00696B),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'End-to-End Encrypted Health Record',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Text(
              _data.verificationId,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeroImagePreview() {
    final firstAtt = _data.attachments.isNotEmpty ? _data.attachments.first : null;
    if (firstAtt != null &&
        ((firstAtt.fileUrl != null && firstAtt.fileUrl!.isNotEmpty) ||
            (firstAtt.filename != null && firstAtt.filename!.isNotEmpty) ||
            _data.id.isNotEmpty)) {
      return AuthenticatedAttachmentPreview(
        fileUrl: firstAtt.fileUrl,
        filename: firstAtt.filename,
        attachmentId: firstAtt.id,
        recordId: _data.id.isNotEmpty ? _data.id : null,
        mimeType: firstAtt.mimeType,
        isPdf: firstAtt.isPdf,
        onTap: () => _openDocument(firstAtt),
      );
    }
    if (_data.previewImage.isNotEmpty &&
        !_data.previewImage.startsWith('http') &&
        !_data.previewImage.startsWith('/')) {
      return Image.asset(
        _data.previewImage,
        fit: BoxFit.contain,
        errorBuilder: (context, error, stackTrace) => const Center(
          child: Icon(Icons.broken_image, color: Colors.white54, size: 48),
        ),
      );
    }

    final isPdf = _data.attachments.isNotEmpty && _data.attachments.first.isPdf;
    return Container(
      color: const Color(0xFF1E293B),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: (isPdf ? const Color(0xFFEF4444) : const Color(0xFF006971)).withValues(alpha: 0.2),
              shape: BoxShape.circle,
            ),
            child: Center(
              child: Icon(
                isPdf ? Icons.picture_as_pdf_rounded : Icons.description_rounded,
                color: isPdf ? const Color(0xFFEF4444) : const Color(0xFF56F5F8),
                size: 28,
              ),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            _data.title,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            _data.attachments.isNotEmpty ? _data.attachments.first.name : _data.recordType,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              color: Colors.white70,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${_data.serviceDate} • ${_data.providerSpecialty}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w400,
              color: const Color(0xFFAB8EFD),
            ),
          ),
        ],
      ),
    );
  }

  /// Hero Panoramic X-Ray Document Card (Figma node 20:25667)
  Widget _buildHeroImageCard() {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Image Preview Container with Overlays
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () => _openDocument(_data.attachments.isNotEmpty
                  ? _data.attachments.first
                  : '${_data.title}.pdf'),
              child: Container(
                height: 224,
                width: double.infinity,
                color: const Color(0xFF213145),
                child: Stack(
                  fit: StackFit.expand,
                  children: [
                    _buildHeroImagePreview(),

                  // Dark gradient scrim
                  Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          const Color(0xFF213145).withValues(alpha: 0.4),
                          Colors.transparent,
                          const Color(0xFF213145).withValues(alpha: 0.8),
                        ],
                      ),
                    ),
                  ),

                  // Top-Left: PDF Report pill
                  Positioned(
                    left: 12,
                    top: 12,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: const Color(0xFF213145).withValues(alpha: 0.75),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.description_outlined, color: Color(0xFFEAF1FF), size: 14),
                          const SizedBox(width: 6),
                          Text(
                            _data.previewTag,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFFEAF1FF),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),

                  // Top-Right: Fullscreen Expander
                  Positioned(
                    right: 12,
                    top: 12,
                    child: GestureDetector(
                      onTap: () => _openDocument(_data.attachments.isNotEmpty
                          ? _data.attachments.first.name
                          : '${_data.title}.pdf'),
                      child: Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: const Color(0xFF213145).withValues(alpha: 0.70),
                          shape: BoxShape.circle,
                        ),
                        child: const Center(
                          child: Icon(Icons.fullscreen_rounded, color: Colors.white, size: 20),
                        ),
                      ),
                    ),
                  ),

                  // Bottom Bar: High-Res OCT Export & P-78102
                  Positioned(
                    left: 12,
                    right: 12,
                    bottom: 12,
                    child: LayoutBuilder(
                      builder: (context, constraints) => Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          ConstrainedBox(
                            constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFF5AF8FB),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Flexible(
                                  child: Text(
                                    _data.previewExportTag,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w600,
                                      color: const Color(0xFFCBDBF5),
                                      letterSpacing: 0.3,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF213145).withValues(alpha: 0.60),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _data.previewCode,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFFF8F9FF),
                              ),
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

            // Card Metadata Header
            Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        _data.title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: MediaQuery.sizeOf(context).width < 360 ? 20 : 24,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: _data.isVerified
                              ? const Color(0xFF56F5F8)
                              : const Color(0xFFEDE7F6),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (_data.isVerified) ...[
                              const Icon(Icons.verified_rounded, size: 13, color: Color(0xFF006E70)),
                              const SizedBox(width: 4),
                            ],
                            Flexible(
                              child: Text(
                                _data.ocrUploadStatus ?? _data.verificationBadgeLabel,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w600,
                                  color: _data.isVerified
                                      ? const Color(0xFF006E70)
                                      : const Color(0xFF4F319C),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Last accessed: ${_data.lastAccessed}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF494552),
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

  /// 4 Quick Action Buttons Grid (Figma node 20:25697)
  Widget _buildQuickActionsGrid() {
    final isFamilyDoc = _data.effectiveIsFamilySupportingDocument;

    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.share_outlined,
                label: 'Share Record',
                isDisabled: isFamilyDoc,
                onTap: () async {
                  if (isFamilyDoc) {
                    _showActionFeedback('Sharing is disabled for family supporting documents to protect member privacy.');
                    return;
                  }
                  await _shareRecordFile();
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildActionButton(
                icon: Icons.file_download_outlined,
                label: 'Download PDF',
                onTap: () async {
                  await _downloadPdf();
                },
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.print_outlined,
                label: 'Print',
                onTap: () async {
                  await _printDocument();
                },
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildActionButton(
                icon: _isFavorite ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                iconColor: _isFavorite ? Colors.red : const Color(0xFF28006D),
                label: _isFavorite ? 'Favorited' : 'Favorite',
                onTap: () async {
                  final newFav = !_isFavorite;
                  setState(() => _isFavorite = newFav);
                  if (_data.id.isNotEmpty && _data.id.length > 5) {
                    await HealthRecordsService.instance.toggleFavorite(_data.id, newFav);
                  }
                  _showActionFeedback(newFav ? 'Added to favorites' : 'Removed from favorites');
                },
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback onTap,
    Color iconColor = const Color(0xFF28006D),
    bool isDisabled = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        constraints: const BoxConstraints(minHeight: 86),
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
        decoration: BoxDecoration(
          color: isDisabled ? const Color(0xFFE9ECF2) : const Color(0xFFD3E4FE),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(
            color: isDisabled
                ? const Color(0xFFD0D5DD)
                : const Color(0xFFCBC4D4).withValues(alpha: 0.30),
          ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000),
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 24,
              color: isDisabled ? const Color(0xFF98A2B3) : iconColor,
            ),
            const SizedBox(height: 8),
            Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: isDisabled ? const Color(0xFF98A2B3) : const Color(0xFF0B1C30),
                letterSpacing: 0.28,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Attending Provider Section (Figma node 20:25723)
  Widget _buildProviderSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Stethoscope + Attending Provider
          Row(
            children: [
              const Icon(Icons.medical_services_outlined, color: Color(0xFF28006D), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Attending Provider',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 12),

          // License Tag
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFE5EEFF),
              borderRadius: BorderRadius.circular(4),
            ),
            child: Text(
              _data.providerLicense,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF28006D),
              ),
            ),
          ),

          const SizedBox(height: 12),

          // Doctor Info Row
          Row(
            children: [
              Container(
                width: 56,
                height: 56,
                decoration: const BoxDecoration(
                  color: Color(0xFF3F1D8B),
                  shape: BoxShape.circle,
                ),
                child: Center(
                  child: Text(
                    _data.providerInitials,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFFAB8EFD),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            _data.providerName,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                        if (_data.isVerified) ...[
                          const SizedBox(width: 6),
                          const Icon(Icons.verified_rounded, size: 16, color: Color(0xFF00696B)),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      _data.providerSpecialty,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                    Text(
                      _data.providerSubSpecialty,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          // Facility & Clinic Info bottom strip
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: LayoutBuilder(
              builder: (context, constraints) => Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ConstrainedBox(
                    constraints: BoxConstraints(maxWidth: constraints.maxWidth),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 16, color: Color(0xFF28006D)),
                        const SizedBox(width: 6),
                        Flexible(
                          child: Text(
                            _data.providerSuite,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  GestureDetector(
                    onTap: () => _showActionFeedback('Clinic Info: Open Mon-Fri 8am-6pm • Tel: (555) 234-8901'),
                    child: Text(
                      'Clinic Info',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF00696B),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  /// Clinical Details Section (Figma node 20:25755)
  Widget _buildClinicalDetailsSection() {
    final patientDisplayName = DemoPatientProfileStore.instance.currentProfile.fullName.trim().isNotEmpty
        ? DemoPatientProfileStore.instance.currentProfile.fullName.trim()
        : _data.patientName;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.assignment_outlined, color: Color(0xFF28006D), size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Clinical Details',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          _buildDetailRow('Record Type', humanReadableCategoryLabel(_data.recordType)),
          const Divider(height: 18, color: Color(0xFFF2F5FF)),
          _buildDetailRow('Service Date', _data.serviceDate),
          if (_data.uploadedAt != null && _data.uploadedAt!.isNotEmpty) ...[
            const Divider(height: 18, color: Color(0xFFF2F5FF)),
            _buildDetailRow('Upload Date', _data.uploadedAt!),
          ],
          const Divider(height: 18, color: Color(0xFFF2F5FF)),
          _buildDetailRow('Patient Name', patientDisplayName),
          const Divider(height: 18, color: Color(0xFFF2F5FF)),
          _buildDetailRow(
            'Patient Care ID',
            (_data.patientId == 'Not recorded' &&
                    _data.recipientType != 'FAMILY_MEMBER' &&
                    DemoPatientProfileStore.instance.patientId.isNotEmpty)
                ? DemoPatientProfileStore.instance.patientId
                : _data.patientId,
          ),

          const SizedBox(height: 12),

          // Primary Diagnosis Box
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Primary Diagnosis / Reason',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF7A7583),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  _data.primaryDiagnosis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 14),

          // Security Audit Badge
          Wrap(
            spacing: 8,
            runSpacing: 6,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Security Audit',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w400,
                  color: const Color(0xFF494552),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: _data.isVerified ? const Color(0xFF00696B) : const Color(0xFF4F319C),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      _data.isVerified ? Icons.verified_user_rounded : Icons.description_outlined,
                      color: Colors.white,
                      size: 12,
                    ),
                    const SizedBox(width: 4),
                    Flexible(
                      child: Text(
                        _data.isVerified
                            ? 'Clinician Verified'
                            : (_data.ocrUploadStatus ?? _data.verificationBadgeLabel),
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildDetailRow(String label, String value, {bool isMultiLine = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: isMultiLine ? CrossAxisAlignment.start : CrossAxisAlignment.center,
      children: [
        Flexible(
          flex: 2,
          child: Text(
            label,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
            ),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          flex: 3,
          child: Text(
            value,
            textAlign: TextAlign.right,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ),
      ],
    );
  }

  /// Attachments Section (Figma node 20:25796)
  Widget _buildAttachmentsSection() {
    final totalSize = _data.attachments.length == 1 ? '1.1 MB' : 'Total 4.5 MB';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    const Icon(Icons.attach_file_rounded, color: Color(0xFF28006D), size: 20),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Attachments (${_data.attachments.length})',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text(
                totalSize,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF7A7583),
                ),
              ),
            ],
          ),

          const SizedBox(height: 14),

          ..._data.attachments.map((att) {
            final isPdf = att.isPdf;
            return Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: _buildAttachmentItem(
                icon: isPdf ? Icons.picture_as_pdf_rounded : Icons.image_rounded,
                iconBg: isPdf ? const Color(0xFFFFDAD6) : const Color(0xFF3F1D8B),
                iconColor: isPdf ? const Color(0xFFBA1A1A) : Colors.white,
                fileName: att.name,
                fileMeta: att.meta,
                onTap: () => _openDocument(att),
                onDownloadTap: () => _downloadAttachment(att),
              ),
            );
          }),
        ],
      ),
    );
  }

  Widget _buildExtractedOcrTextSection() {
    final structuredFromNotes = OcrDocumentFormatter.parse(
      rawOcrText: null,
      rawClinicalNotes: _data.doctorObservations,
      category: _data.category,
      ocrStatus: _data.ocrUploadStatus,
    );
    final formattedDoc = OcrDocumentFormatter.parse(
          rawOcrText: _data.ocrText,
          rawClinicalNotes: null,
          category: _data.category,
          ocrStatus: _data.ocrUploadStatus,
        );
    final effectiveDoc =
        (structuredFromNotes != null &&
                (formattedDoc == null || !formattedDoc.isStructuredFallback))
            ? structuredFromNotes
            : formattedDoc;

    return Container(
      key: const Key('extracted_document_text_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0xFFE7ECF6),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.article_outlined,
                color: Color(0xFF28006D),
                size: 20,
              ),
              const SizedBox(width: 8),
              Flexible(
                child: Text(
                  'Extracted Document Text',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (effectiveDoc == null)
            Text(
              'OCR text is not available for this document.',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF7A7583),
                height: 1.5,
              ),
            )
          else
            Container(
              width: double.infinity,
              constraints: const BoxConstraints(maxHeight: 360),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FF),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: const Color(0xFFE7ECF6)),
              ),
              child: SingleChildScrollView(
                child: SelectionArea(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (effectiveDoc.isStructuredFallback) ...[
                        Text(
                          'Extracted Document Information',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF5D5768),
                          ),
                        ),
                        const SizedBox(height: 6),
                      ],
                      if (effectiveDoc.documentTitle != null &&
                          effectiveDoc.documentTitle!.trim().isNotEmpty) ...[
                        Text(
                          effectiveDoc.documentTitle!.trim(),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                            height: 1.4,
                          ),
                        ),
                        const SizedBox(height: 8),
                      ],
                      for (int i = 0; i < effectiveDoc.sections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 10),
                        if (effectiveDoc.sections[i].heading != null &&
                            effectiveDoc.sections[i].heading!.trim().isNotEmpty) ...[
                          Text(
                            effectiveDoc.sections[i].heading!.trim(),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF28006D),
                              height: 1.4,
                            ),
                          ),
                          const SizedBox(height: 4),
                        ],
                        for (final line in effectiveDoc.sections[i].lines)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 3),
                            child: Text(
                              line,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w400,
                                color: const Color(0xFF1D1B20),
                                height: 1.5,
                              ),
                            ),
                          ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildAttachmentItem({
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
    required String fileName,
    required String fileMeta,
    required VoidCallback onTap,
    required VoidCallback onDownloadTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(
          color: const Color(0xFFEFF4FF),
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: [
            Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Center(
                child: Icon(icon, color: iconColor, size: 20),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    fileName,
                    maxLines: 1,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF0B1C30),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 2),
                  Text(
                    fileMeta,
                    maxLines: 1,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF7A7583),
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ),
            ),
            const SizedBox(width: 8),
            InkWell(
              onTap: onDownloadTap,
              borderRadius: BorderRadius.circular(16),
              child: Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: const Color(0xFF28006D).withValues(alpha: 0.08),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Icon(
                    Icons.arrow_downward_rounded,
                    size: 18,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDigitalPrescriptionCard() {
    final meds = _data.prescribedMedications;
    final statusText = _data.prescriptionStatus ?? _data.verificationBadgeLabel;
    final refillsText = _data.maxRefills != null
        ? '${_data.refillsCompleted ?? 0} of ${_data.maxRefills} refills used'
        : '${_data.refillsCompleted ?? 0} refills completed';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD6C9F8), width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDE7F6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(Icons.medication_rounded, color: Color(0xFF28006D), size: 20),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Digital Prescription',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          Text(
                            '${_data.previewCode} • ${_data.serviceDate}',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF6B7280),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Flexible(
                flex: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE6F4EA),
                    borderRadius: BorderRadius.circular(9999),
                  ),
                  child: Text(
                    statusText,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF006E70),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          const Divider(height: 1, color: Color(0xFFE7ECF6)),
          const SizedBox(height: 12),
          Text(
            'MEDICATION REGIMEN (${meds.isEmpty ? 1 : meds.length})',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11,
              fontWeight: FontWeight.w700,
              letterSpacing: 0.6,
              color: const Color(0xFF4F319C),
            ),
          ),
          const SizedBox(height: 8),
          if (meds.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FF),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFE7ECF6)),
              ),
              child: Text(
                _data.title,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            )
          else
            ...meds.asMap().entries.map((entry) {
              final idx = entry.key;
              final med = entry.value;
              final drug = med['drugName']?.toString() ?? med['name']?.toString() ?? 'Medication';
              final strength = med['strength']?.toString() ?? '';
              final dosage = med['dosage']?.toString() ?? '';
              final form = med['formulation']?.toString() ?? med['form']?.toString() ?? '';
              final route = med['route']?.toString() ?? '';
              final freq = med['frequency']?.toString() ?? '';
              final duration = med['durationDays'] != null
                  ? '${med['durationDays']} days'
                  : (med['duration']?.toString() ?? '');
              final qty = med['quantity']?.toString() ?? '';
              final instructions = med['instructions']?.toString() ?? '';

              return Container(
                width: double.infinity,
                margin: const EdgeInsets.only(bottom: 8),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFF8F9FF),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFE7ECF6)),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${idx + 1}. $drug${strength.isNotEmpty ? ' ($strength)' : ''}${dosage.isNotEmpty && dosage != strength ? ' • $dosage' : ''}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Wrap(
                      spacing: 10,
                      runSpacing: 4,
                      children: [
                        if (form.isNotEmpty) _rxMetaChip('Form', form),
                        if (route.isNotEmpty) _rxMetaChip('Route', route),
                        if (freq.isNotEmpty) _rxMetaChip('Frequency', freq),
                        if (duration.isNotEmpty) _rxMetaChip('Duration', duration),
                        if (qty.isNotEmpty) _rxMetaChip('Qty', qty),
                      ],
                    ),
                    if (instructions.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        'Instructions: $instructions',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          color: const Color(0xFF494552),
                        ),
                      ),
                    ],
                  ],
                ),
              );
            }),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Text(
                'Refills: $refillsText',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                ),
              ),
              Text(
                _data.providerSubSpecialty,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF00696B),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _rxMetaChip(String label, String value) {
    return Text(
      '$label: $value',
      style: GoogleFonts.plusJakartaSans(
        fontSize: 12,
        fontWeight: FontWeight.w500,
        color: const Color(0xFF494552),
      ),
    );
  }

  Widget _buildConsultationReportCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFD6E4FF), width: 1.2),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), blurRadius: 4, offset: Offset(0, 2)),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: const Icon(Icons.assignment_ind_rounded, color: Color(0xFF28006D), size: 20),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Consultation Report',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    Text(
                      '${_data.encounterType ?? 'Consultation'} • ${_data.serviceDate}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF6B7280),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: Color(0xFFE7ECF6)),
          const SizedBox(height: 10),
          _consultationField('Chief Complaint', _data.primaryDiagnosis),
          if (_data.vitalSigns.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              'Vital Signs',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF4F319C),
              ),
            ),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: _data.vitalSigns.map((v) {
                final name = v['type']?.toString() ?? v['name']?.toString() ?? 'Vital';
                final val = v['value']?.toString() ?? 'Not recorded';
                final unit = v['unit']?.toString() ?? '';
                return Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE7ECF6)),
                  ),
                  child: Text(
                    '$name: $val${unit.isNotEmpty ? ' $unit' : ''}',
                    style: GoogleFonts.plusJakartaSans(fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                );
              }).toList(),
            ),
          ],
          if (_data.treatmentPlan != null && _data.treatmentPlan!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _consultationField('Treatment Plan', _data.treatmentPlan!.trim()),
          ],
          if (_data.followUpInstructions != null && _data.followUpInstructions!.trim().isNotEmpty) ...[
            const SizedBox(height: 8),
            _consultationField('Follow-Up Instructions', _data.followUpInstructions!.trim()),
          ],
        ],
      ),
    );
  }

  Widget _consultationField(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 12,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF4F319C),
          ),
        ),
        const SizedBox(height: 2),
        Text(
          value.isNotEmpty ? value : 'Not recorded',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13.5,
            color: const Color(0xFF191C1E),
            height: 1.4,
          ),
        ),
      ],
    );
  }

  /// Patient Notes Card: Doctor's Observations (Figma node 20:25833)
  Widget _buildDoctorObservationsCard() {
    final rawObs = _data.doctorObservations.trim();
    final isOcrDerived = StructuredClinicalNotesView.isOcrDerivedContent(rawObs);
    final hasGenuineObservations =
        !isOcrDerived &&
        rawObs.isNotEmpty &&
        rawObs.toLowerCase() != 'not recorded';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: const Color(0xFFE7ECF6),
              width: 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                blurRadius: 1,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        const Icon(Icons.comment_outlined, color: Color(0xFF28006D), size: 18),
                        const SizedBox(width: 8),
                        Flexible(
                          child: Text(
                            "Doctor's Observations",
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Icon(Icons.lock_outline_rounded, color: Color(0xFF7A7583), size: 18),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF4FF),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: hasGenuineObservations
                    ? StructuredClinicalNotesView(
                        rawText: rawObs,
                        plainTextStyle: GoogleFonts.plusJakartaSans(
                          fontSize: 15,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF494552),
                          height: 1.5,
                        ),
                      )
                    : Text(
                        'No doctor observations recorded',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: const Color(0xFF64748B),
                          height: 1.5,
                        ),
                      ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  const Icon(Icons.access_time_rounded, size: 14, color: Color(0xFF7A7583)),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Last updated: ${_data.observationsDate}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF7A7583),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        if (isOcrDerived) ...[
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: const Color(0xFFE7ECF6),
                width: 1,
              ),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 1,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.document_scanner_outlined, color: Color(0xFF006971), size: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Extracted Document Information',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8FAFC),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE2E8F0)),
                  ),
                  child: StructuredClinicalNotesView(rawText: rawObs),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}

