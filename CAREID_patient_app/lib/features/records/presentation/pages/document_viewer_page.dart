import 'dart:ui';
import 'dart:io';
import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:open_filex/open_filex.dart';
import 'package:path_provider/path_provider.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_constants.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';

/// Page 31: Document Viewer
/// Figma node: 20:32097
/// Canvas: Careid patient app (x: 14104, y: 0, width: 390, height: 862)
///
/// Features:
/// - Fixed Frosted Top App Bar (Document title, back chevron, "Done" button)
/// - Floating Zoom & Orientation Controls Bar (Zoom In, Zoom Out, 100% scale indicator, Rotate 90°, Fullscreen toggle)
/// - Interactive pan/zoom Document Canvas with TransformationController
/// - Care ID Verified Security Protocol bottom floating pill
/// - Floating Action Button for Downloading/Exporting Document
/// - Docked unified CareID Bottom Navigation Bar
class DocumentViewerPage extends StatefulWidget {
  final String? documentTitle;

  const DocumentViewerPage({
    super.key,
    this.documentTitle,
  });

  @override
  State<DocumentViewerPage> createState() => _DocumentViewerPageState();
}

class _DocumentViewerPageState extends State<DocumentViewerPage> {
  final TransformationController _transformationController = TransformationController();
  double _currentScale = 1.0;
  int _rotationQuarterTurns = 0;
  bool _isFullscreen = false;

  @override
  void initState() {
    super.initState();
    _transformationController.addListener(_onTransformationChanged);
  }

  void _onTransformationChanged() {
    final scale = _transformationController.value.getMaxScaleOnAxis();
    if (mounted && (scale - _currentScale).abs() > 0.05) {
      setState(() {
        _currentScale = scale;
      });
    }
  }

  @override
  void dispose() {
    _transformationController.removeListener(_onTransformationChanged);
    _transformationController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    final newScale = (_currentScale * 1.25).clamp(0.5, 4.0);
    _setScale(newScale);
  }

  void _zoomOut() {
    final newScale = (_currentScale / 1.25).clamp(0.5, 4.0);
    _setScale(newScale);
  }

  void _resetZoom() {
    _setScale(1.0);
  }

  void _setScale(double targetScale) {
    setState(() {
      _currentScale = targetScale;
      _transformationController.value = Matrix4.diagonal3Values(targetScale, targetScale, 1.0);
    });
  }

  void _rotateDocument() {
    setState(() {
      _rotationQuarterTurns = (_rotationQuarterTurns + 1) % 4;
    });
  }

  void _toggleFullscreen() {
    setState(() {
      _isFullscreen = !_isFullscreen;
    });
  }

  Future<void> _openPdf(Uint8List? bytes, String title, [String? fileUrl]) async {
    try {
      final tempDir = await getTemporaryDirectory();
      final safeName = title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
      final file = File('${tempDir.path}/$safeName');
      if (bytes != null && bytes.isNotEmpty) {
        await file.writeAsBytes(bytes);
      } else if (fileUrl != null && fileUrl.isNotEmpty) {
        final res = await HealthRecordsService.instance.downloadAttachmentBytes(fileUrl);
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          await file.writeAsBytes(res.data!);
        }
      } else {
        final res = await HealthRecordsService.instance.exportRecordsPdf();
        if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
          await file.writeAsBytes(res.data!);
        }
      }
      if (await file.exists()) {
        await OpenFilex.open(file.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Could not open document: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  void _downloadDocument(String title, [String? fileUrl, Uint8List? existingBytes]) async {
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Row(
          children: [
            const SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Downloading $title from Care ID Vault...',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
        backgroundColor: const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
        duration: const Duration(seconds: 2),
      ),
    );

    try {
      List<int>? bytes = existingBytes;
      if ((bytes == null || bytes.isEmpty) && fileUrl != null && fileUrl.isNotEmpty) {
        final res = await HealthRecordsService.instance.downloadAttachmentBytes(fileUrl);
        if (res.isSuccess && res.data != null) {
          bytes = res.data;
        }
      }
      if (bytes == null || bytes.isEmpty) {
        final res = await HealthRecordsService.instance.exportRecordsPdf();
        if (res.isSuccess && res.data != null) {
          bytes = res.data;
        }
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).hideCurrentSnackBar();

      if (bytes != null && bytes.isNotEmpty) {
        final dir = await getApplicationDocumentsDirectory();
        final safeName = title.replaceAll(RegExp(r'[^a-zA-Z0-9._-]'), '_');
        final file = File('${dir.path}/$safeName');
        await file.writeAsBytes(bytes);

        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Row(
              children: [
                const Icon(Icons.download_done_rounded, color: Colors.white, size: 20),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Downloaded $safeName (${(bytes.length / 1024).toStringAsFixed(1)} KB) to device storage',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                    ),
                  ),
                ),
              ],
            ),
            backgroundColor: const Color(0xFF006971),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 3),
          ),
        );
        await OpenFilex.open(file.path);
      } else {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Unable to download $title from vault',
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
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Download failed: $e'),
            backgroundColor: Colors.red.shade700,
          ),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final routeArgs = ModalRoute.of(context)?.settings.arguments;
    String title = widget.documentTitle ?? 'Clinical Document.pdf';
    Uint8List? fileBytes;
    String? fileUrl;
    String? filePath;
    String? mimeType;

    if (routeArgs is String) {
      title = routeArgs;
    } else if (routeArgs is Map) {
      if (routeArgs['title'] is String) title = routeArgs['title'] as String;
      if (routeArgs['filename'] is String) title = routeArgs['filename'] as String;
      if (routeArgs['fileBytes'] is Uint8List) {
        fileBytes = routeArgs['fileBytes'] as Uint8List;
      } else if (routeArgs['fileBytes'] is List<int>) {
        fileBytes = Uint8List.fromList(routeArgs['fileBytes'] as List<int>);
      }
      if (routeArgs['fileUrl'] is String) fileUrl = routeArgs['fileUrl'] as String;
      if (routeArgs['filePath'] is String) filePath = routeArgs['filePath'] as String;
      if (routeArgs['mimeType'] is String) mimeType = routeArgs['mimeType'] as String;
    }

    final bool isPdf = (mimeType?.toLowerCase().contains('pdf') ?? false) ||
        title.toLowerCase().endsWith('.pdf');

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          // Main Interactive Document Canvas
          Positioned.fill(
            child: Padding(
              padding: EdgeInsets.only(
                top: _isFullscreen ? 0 : 136,
                bottom: _isFullscreen ? 0 : 20,
              ),
              child: Center(
                child: InteractiveViewer(
                  transformationController: _transformationController,
                  minScale: 0.5,
                  maxScale: 4.0,
                  child: RotatedBox(
                    quarterTurns: _rotationQuarterTurns,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: const Color(0xFF213145),
                        borderRadius: BorderRadius.circular(12),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x1F000000),
                            blurRadius: 16,
                            offset: Offset(0, 8),
                          ),
                        ],
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(12),
                        child: isPdf
                            ? Container(
                                width: 340,
                                padding: const EdgeInsets.all(24),
                                color: const Color(0xFF0F172A),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 64,
                                      height: 64,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEF4444).withValues(alpha: 0.2),
                                        shape: BoxShape.circle,
                                      ),
                                      child: const Center(
                                        child: Icon(Icons.picture_as_pdf_rounded, color: Color(0xFFEF4444), size: 36),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    Text(
                                      title,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w700,
                                        color: Colors.white,
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      fileBytes != null
                                          ? 'Encrypted PDF Document • ${(fileBytes.length / 1024).toStringAsFixed(1)} KB'
                                          : 'Encrypted CareID Vault PDF Document',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: const Color(0xFF94A3B8),
                                      ),
                                      textAlign: TextAlign.center,
                                    ),
                                    const SizedBox(height: 20),
                                    ElevatedButton.icon(
                                      onPressed: () => _openPdf(fileBytes, title, fileUrl),
                                      style: ElevatedButton.styleFrom(
                                        backgroundColor: const Color(0xFF006971),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                                      ),
                                      icon: const Icon(Icons.open_in_new_rounded, size: 18),
                                      label: Text(
                                        'Open in Document Viewer',
                                        style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w600, fontSize: 13),
                                      ),
                                    ),
                                  ],
                                ),
                              )
                            : (fileBytes != null && fileBytes.isNotEmpty)
                                ? Image.memory(
                                    fileBytes,
                                    fit: BoxFit.contain,
                                    errorBuilder: (ctx, err, st) => _buildDocumentUnavailable(),
                                  )
                                : (filePath != null && File(filePath).existsSync())
                                    ? Image.file(
                                        File(filePath),
                                        fit: BoxFit.contain,
                                        errorBuilder: (ctx, err, st) => _buildDocumentUnavailable(),
                                      )
                                    : (fileUrl != null && fileUrl.isNotEmpty)
                                        ? Builder(
                                            builder: (ctx) {
                                              String resolved = fileUrl!;
                                              if (resolved.startsWith('/')) {
                                                String base = ApiConstants.baseUrl;
                                                if (base.endsWith('/api/v1') && resolved.startsWith('/api/v1/')) {
                                                  base = base.substring(0, base.length - '/api/v1'.length);
                                                }
                                                resolved = '$base$resolved';
                                              }
                                              final tok = SessionManager.instance.accessToken ?? '';
                                              if (tok.isNotEmpty) {
                                                resolved = '$resolved${resolved.contains('?') ? '&' : '?'}token=$tok';
                                              }
                                              return Image.network(
                                                resolved,
                                                fit: BoxFit.contain,
                                                headers: tok.isNotEmpty ? {'Authorization': 'Bearer $tok'} : null,
                                                errorBuilder: (ctx, err, st) => _buildDocumentUnavailable(),
                                              );
                                            },
                                          )
                                        : _buildDocumentUnavailable(),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Care ID Security Protocol Overlay Badge (Figma node 20:32102)
          if (!_isFullscreen)
            Positioned(
              left: 16,
              right: 16,
              bottom: 96,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(12),
                child: BackdropFilter(
                  filter: ImageFilter.blur(sigmaX: 8, sigmaY: 8),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFE5EEFF).withValues(alpha: 0.90),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.50),
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          blurRadius: 10,
                          offset: Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: const BoxDecoration(
                            color: Color(0xFF28006D),
                            shape: BoxShape.circle,
                          ),
                          child: const Center(
                            child: Icon(
                              Icons.verified_user_rounded,
                              color: Color(0xFF56F5F8),
                              size: 18,
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                title,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                  color: const Color(0xFF0B1C30),
                                ),
                                overflow: TextOverflow.ellipsis,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                'Verified by Care ID Security Protocol • May 14, 2024',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),

          // Floating Download FAB (Figma node 20:32112)
          Positioned(
            right: 20,
            bottom: 24,
            child: GestureDetector(
              key: const Key('document_viewer_download_fab'),
              onTap: () => _downloadDocument(title, fileUrl, fileBytes),
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Color(0xFFA44CFF),
                      Color(0xFF5B14B8),
                    ],
                  ),
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x335B14B8),
                      blurRadius: 12,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.file_download_rounded,
                    color: Colors.white,
                    size: 24,
                  ),
                ),
              ),
            ),
          ),

          // Floating Viewer Controls Bar (Figma node 20:32116)
          if (!_isFullscreen)
            Positioned(
              top: 72 + MediaQuery.of(context).padding.top,
              left: 16,
              right: 16,
              child: _buildControlsBar(),
            ),

          // Top Header App Bar (Figma node 20:32136)
          if (!_isFullscreen)
            Positioned(
              top: 0,
              left: 0,
              right: 0,
              child: _buildTopAppBar(title),
            ),
        ],
      ),

      // Docked unified Bottom Navigation Bar (Tab 1: Records active)
      bottomNavigationBar: _isFullscreen
          ? null
          : const CareIDBottomNavBar(
              currentIndex: 1,
            ),
    );
  }

  /// Top App Bar (Figma node 20:32136)
  Widget _buildTopAppBar(String title) {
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
            color: Colors.white.withValues(alpha: 0.92),
            border: const Border(
              bottom: BorderSide(
                color: Color(0xFFE5E7EB),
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
              // Left: Back button + Document title
              Expanded(
                child: Row(
                  children: [
                    GestureDetector(
                      key: const Key('document_viewer_back_button'),
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 36,
                        height: 36,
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
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: Colors.black,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
              ),

              const SizedBox(width: 12),

              // Right: Done button
              GestureDetector(
                key: const Key('document_viewer_done_button'),
                onTap: () => Navigator.of(context).pop(),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 8),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF2F5FF),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFE7ECF6)),
                  ),
                  child: Text(
                    'Done',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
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

  /// Floating Controls Bar (Figma node 20:32116)
  Widget _buildControlsBar() {
    final scalePercent = (_currentScale * 100).round();

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: const Color(0xFFE5E7EB),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000),
            blurRadius: 12,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceEvenly,
        children: [
          // Zoom Out
          IconButton(
            onPressed: _zoomOut,
            icon: const Icon(Icons.remove_rounded, color: Color(0xFF0B1C30), size: 20),
            visualDensity: VisualDensity.compact,
            tooltip: 'Zoom Out',
          ),

          _buildVerticalDivider(),

          // Scale Percentage Indicator / Reset
          GestureDetector(
            onTap: _resetZoom,
            child: Container(
              constraints: const BoxConstraints(minWidth: 48),
              child: Text(
                '$scalePercent%',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ),
          ),

          _buildVerticalDivider(),

          // Zoom In
          IconButton(
            onPressed: _zoomIn,
            icon: const Icon(Icons.add_rounded, color: Color(0xFF0B1C30), size: 20),
            visualDensity: VisualDensity.compact,
            tooltip: 'Zoom In',
          ),

          _buildVerticalDivider(),

          // Rotate
          IconButton(
            onPressed: _rotateDocument,
            icon: const Icon(Icons.rotate_right_rounded, color: Color(0xFF0B1C30), size: 20),
            visualDensity: VisualDensity.compact,
            tooltip: 'Rotate 90°',
          ),

          _buildVerticalDivider(),

          // Fullscreen Toggle
          IconButton(
            onPressed: _toggleFullscreen,
            icon: Icon(
              _isFullscreen ? Icons.fullscreen_exit_rounded : Icons.fullscreen_rounded,
              color: const Color(0xFF0B1C30),
              size: 20,
            ),
            visualDensity: VisualDensity.compact,
            tooltip: 'Toggle Fullscreen',
          ),
        ],
      ),
    );
  }

  Widget _buildVerticalDivider() {
    return Container(
      width: 1,
      height: 20,
      color: const Color(0xFFE5E7EB),
    );
  }

  Widget _buildDocumentUnavailable() {
    return Container(
      height: 280,
      alignment: Alignment.center,
      padding: const EdgeInsets.all(24),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.description_outlined,
            size: 48,
            color: Color(0xFF7A7583),
          ),
          const SizedBox(height: 12),
          Text(
            'Document unavailable',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }
}


