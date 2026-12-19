import 'dart:typed_data';
import 'package:flutter/material.dart';
import 'package:http/http.dart' as http;
import 'package:printing/printing.dart';
import '../../core/constants/api_constants.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Medical Document Viewer Screen
/// Matches Figma Node 10:2244 ("Medical Document Viewer")
class MedicalDocumentViewerScreen extends StatefulWidget {
  final MedicalRecordItem? recordArg;

  @visibleForTesting
  static http.Client? testHttpClient;

  const MedicalDocumentViewerScreen({super.key, this.recordArg});

  @override
  State<MedicalDocumentViewerScreen> createState() =>
      _MedicalDocumentViewerScreenState();
}

class _MedicalDocumentViewerScreenState
    extends State<MedicalDocumentViewerScreen> {
  late final TransformationController _transformationController;
  double _zoomLevel = 1.0;
  int _currentPage = 1;
  final int _totalPages = 1;
  String? _authToken;
  String? _resolvedPatientName;
  Uint8List? _documentBytes;
  bool _resolvedIsPdf = false;
  bool _isLoadingDocument = true;
  String? _documentError;
  bool _hasInitializedDoc = false;

  @override
  void initState() {
    super.initState();
    _transformationController = TransformationController();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_hasInitializedDoc) {
      _hasInitializedDoc = true;
      _initDocument();
    }
  }

  Future<void> _initDocument() async {
    final record = _resolveRecord(context);
    final token = await SessionService().getAccessToken();
    if (!mounted) return;
    setState(() => _authToken = token);

    if (record == null) {
      setState(() => _isLoadingDocument = false);
      return;
    }

    if (record.patientName != null && record.patientName!.isNotEmpty) {
      setState(() => _resolvedPatientName = record.patientName);
    } else if (record.patientId.isNotEmpty) {
      try {
        final pat = await DoctorService().getPatientById(record.patientId);
        if (mounted && pat.isNotEmpty) {
          final name = pat['fullName']?.toString() ??
              [pat['firstName'], pat['lastName']]
                  .where((e) => e != null && e.toString().isNotEmpty)
                  .join(' ');
          if (name.isNotEmpty) {
            setState(() => _resolvedPatientName = name);
          }
        }
      } catch (_) {}
    }

    final docUrl = record.documentUrl;
    if (record.hasDocument && docUrl != null && docUrl.isNotEmpty) {
      await _loadDocumentBytes(record, docUrl);
    } else {
      setState(() => _isLoadingDocument = false);
    }
  }

  bool _looksLikePdfBytes(Uint8List data) =>
      data.length >= 4 &&
      data[0] == 0x25 &&
      data[1] == 0x50 &&
      data[2] == 0x44 &&
      data[3] == 0x46;

  bool _looksLikeImageBytes(Uint8List data) {
    final isJpeg = data.length >= 3 &&
        data[0] == 0xFF &&
        data[1] == 0xD8 &&
        data[2] == 0xFF;
    final isPng = data.length >= 8 &&
        data[0] == 0x89 &&
        data[1] == 0x50 &&
        data[2] == 0x4E &&
        data[3] == 0x47 &&
        data[4] == 0x0D &&
        data[5] == 0x0A &&
        data[6] == 0x1A &&
        data[7] == 0x0A;
    final isWebp = data.length >= 12 &&
        data[0] == 0x52 &&
        data[1] == 0x49 &&
        data[2] == 0x46 &&
        data[3] == 0x46 &&
        data[8] == 0x57 &&
        data[9] == 0x45 &&
        data[10] == 0x42 &&
        data[11] == 0x50;
    return isJpeg || isPng || isWebp;
  }

  bool _isPdfRecord(MedicalRecordItem record, String docUrl) {
    final mime = (record.mimeType ?? '').toLowerCase();
    final cleanUrl = docUrl.split('?').first.toLowerCase();
    return mime.contains('pdf') || cleanUrl.endsWith('.pdf');
  }

  Map<String, String>? _authHeadersForUrl(String docUrl) {
    if (_authToken == null || _authToken!.isEmpty) return null;
    final parsedDoc = Uri.tryParse(docUrl);
    final parsedBase = Uri.tryParse(ApiConstants.baseUrl);
    if (parsedDoc != null &&
        parsedBase != null &&
        parsedDoc.hasScheme &&
        parsedDoc.host.isNotEmpty &&
        parsedDoc.host != parsedBase.host) {
      return null;
    }
    return <String, String>{'Authorization': 'Bearer $_authToken'};
  }

  Future<void> _loadDocumentBytes(MedicalRecordItem record, String docUrl) async {
    setState(() {
      _isLoadingDocument = true;
      _documentError = null;
      _documentBytes = null;
    });
    try {
      final headers = _authHeadersForUrl(docUrl) ?? <String, String>{};
      final client = MedicalDocumentViewerScreen.testHttpClient ?? http.Client();
      final shouldClose = MedicalDocumentViewerScreen.testHttpClient == null;
      http.Response resp;
      try {
        resp = await client
            .get(Uri.parse(docUrl), headers: headers)
            .timeout(const Duration(seconds: 30));
        if (resp.statusCode == 404 &&
            record.attachmentId != null &&
            record.attachmentId!.isNotEmpty) {
          final fallbackRaw = await AttachmentService().getDownloadUrlStrict(
            record.attachmentId!,
          );
          if (fallbackRaw != null && fallbackRaw.trim().isNotEmpty) {
            final fallbackUrl = fallbackRaw.trim().startsWith('/')
                ? '${ApiConstants.baseUrl.replaceFirst(RegExp(r'/api/v1$'), '')}${fallbackRaw.trim()}'
                : fallbackRaw.trim();
            final fallbackHeaders =
                _authHeadersForUrl(fallbackUrl) ?? <String, String>{};
            resp = await client
                .get(Uri.parse(fallbackUrl), headers: fallbackHeaders)
                .timeout(const Duration(seconds: 30));
          }
        }
      } finally {
        if (shouldClose) client.close();
      }
      if (!mounted) return;
      if (resp.statusCode == 401 || resp.statusCode == 403) {
        throw Exception('Access denied or clinical consent has expired.');
      }
      if (resp.statusCode == 404) {
        throw Exception('Original document is unavailable.');
      }
      if (resp.statusCode < 200 || resp.statusCode >= 300) {
        throw Exception('Unable to load original document.');
      }
      final bytes = resp.bodyBytes;
      if (bytes.isEmpty) {
        throw Exception('Original document file is empty.');
      }
      final isPdf = _looksLikePdfBytes(bytes) ||
          (!_looksLikeImageBytes(bytes) && _isPdfRecord(record, docUrl));
      if (!isPdf && !_looksLikeImageBytes(bytes)) {
        throw Exception('Invalid or unsupported document file.');
      }
      setState(() {
        _documentBytes = bytes;
        _resolvedIsPdf = isPdf;
        _isLoadingDocument = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingDocument = false;
        _documentError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _zoomIn() {
    setState(() {
      _zoomLevel = (_zoomLevel + 0.25).clamp(0.5, 3.0);
      _transformationController.value =
          Matrix4.diagonal3Values(_zoomLevel, _zoomLevel, 1.0);
    });
  }

  void _zoomOut() {
    setState(() {
      _zoomLevel = (_zoomLevel - 0.25).clamp(0.5, 3.0);
      _transformationController.value =
          Matrix4.diagonal3Values(_zoomLevel, _zoomLevel, 1.0);
    });
  }

  void _resetZoom() {
    setState(() {
      _zoomLevel = 1.0;
      _transformationController.value = Matrix4.identity();
    });
  }

  void _previousPage() {
    if (_currentPage > 1) {
      setState(() {
        _currentPage--;
      });
    }
  }

  void _nextPage() {
    if (_currentPage < _totalPages) {
      setState(() {
        _currentPage++;
      });
    }
  }

  MedicalRecordItem? _resolveRecord(BuildContext context) {
    if (widget.recordArg != null) return widget.recordArg!;
    final routeArg = ModalRoute.of(context)?.settings.arguments;
    if (routeArg is MedicalRecordItem) return routeArg;
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final record = _resolveRecord(context);
    if (record == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Document Viewer')),
        body: const Center(
          child: Text('Original document unavailable: no record provided.'),
        ),
      );
    }

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        // Figma Node 10:2244 background gradient:
        // linear-gradient(114.39deg, rgb(255, 247, 237) 0%, rgb(245, 243, 255) 50%)
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.8, -0.6),
            end: Alignment(0.8, 0.6),
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              // 1. Header - TopAppBar (Figma Node 10:2245)
              _buildTopAppBar(context),

              // 2. Document Sub-Header / Action Bar (Figma Node 10:2252)
              _buildSubHeader(context, record),

              // 3. Main Viewer Canvas & Floating Controls (Figma Node 10:2272)
              Expanded(child: _buildMainCanvas(context, record)),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 1. Header - TopAppBar (Figma Node 10:2245)
  // Height: 56px, background: #F8F9FA, px: 24px, py: 8px
  // ==========================================
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 56,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Back Button (Figma Node 10:2246)
          GestureDetector(
            onTap: () => Navigator.maybePop(context),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              decoration: const BoxDecoration(shape: BoxShape.circle),
              child: const Icon(
                Icons.arrow_back_rounded,
                size: 20,
                color: Color(0xFF28006D),
              ),
            ),
          ),

          // Center: CareID Logo (Figma Node 10:2249)
          GestureDetector(
            onTap: () {
              Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
            },
            behavior: HitTestBehavior.opaque,
            child: Image.asset(
              'assets/images/careid_appbar_clean.png',
              width: 98,
              height: 22.05,
              fit: BoxFit.contain,
              errorBuilder: (context, error, stackTrace) => const Text(
                'CareID',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF28006D),
                ),
              ),
            ),
          ),

          // Right: Doctor Profile Avatar (Figma Node 10:2250)
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(context, AppRoutes.doctorProfile);
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
              ),
              child: const DoctorAvatarWidget(size: 40),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 2. Document Sub-Header / Action Bar (Figma Node 10:2252)
  // Height: ~121px, background: white, px: 24, pt: 12, pb: 13
  // ==========================================
  Widget _buildSubHeader(BuildContext context, MedicalRecordItem record) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.fromLTRB(24, 12, 24, 13),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: Color(0x33CBC4D4), // rgba(203,196,212,0.2)
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // Left: Document Icon Badge + Titles (Figma Node 10:2253)
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Deep Purple Document Badge (Figma Node 10:2254)
                Container(
                  width: 32,
                  height: 36,
                  decoration: BoxDecoration(
                    color: const Color(0xFF3F1D8B),
                    borderRadius: BorderRadius.circular(8),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D000000),
                        blurRadius: 1,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.article_outlined,
                    size: 18,
                    color: Colors.white,
                  ),
                ),
                const SizedBox(width: 16),

                // Title + Subtitle (Figma Node 10:2257)
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Heading 2 (Figma Node 10:2258)
                      Text(
                        record.title,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF191C1D),
                          height: 1.25,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),

                      // Subtitle
                      Text(
                        'Patient: ${_resolvedPatientName ?? record.patientName ?? 'Authorized Patient'}\n• ${record.date}',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF494552),
                          height: 1.3,
                        ),
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 8),

          // Right: 3 Action Buttons (Figma Node 10:2262)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // 1. Search Button (Figma Node 10:2263)
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Searching in document...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 34,
                  height: 34,
                  alignment: Alignment.center,
                  decoration: const BoxDecoration(shape: BoxShape.circle),
                  child: const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // 2. Download Button (Figma Node 10:2266)
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text(
                          'Document downloaded to secure hospital vault',
                        ),
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0x4D006971), // rgba(0,105,113,0.3)
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.file_download_outlined,
                    size: 16,
                    color: Color(0xFF006971),
                  ),
                ),
              ),
              const SizedBox(width: 6),

              // 3. Share Button (Figma Node 10:2269)
              GestureDetector(
                onTap: () {
                  ScaffoldMessenger.of(context)
                    ..hideCurrentSnackBar()
                    ..showSnackBar(
                      const SnackBar(
                        content: Text('Sharing document...'),
                        duration: Duration(seconds: 2),
                      ),
                    );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  height: 34,
                  padding: const EdgeInsets.symmetric(horizontal: 14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF8F9FA),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: const Color(0xFFCBC4D4),
                      width: 1,
                    ),
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.share_outlined,
                    size: 16,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 3. Main Viewer Canvas & Floating Controls (Figma Node 10:2272)
  // Background: #D9DADB
  // ==========================================
  Widget _buildMainCanvas(BuildContext context, MedicalRecordItem record) {
    return Container(
      width: double.infinity,
      color: const Color(0xFFD9DADB),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Interactive Pan & Zoom Document Canvas
          Positioned.fill(
            child: InteractiveViewer(
              transformationController: _transformationController,
              minScale: 0.5,
              maxScale: 3.5,
              onInteractionUpdate: (_) {
                final currentScale = _transformationController.value
                    .getMaxScaleOnAxis();
                if ((currentScale - _zoomLevel).abs() > 0.05) {
                  setState(() {
                    _zoomLevel = currentScale;
                  });
                }
              },
              child: Center(
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 24,
                  ),
                  child: _buildDocumentSheet(record),
                ),
              ),
            ),
          ),

          // Floating Controls Pill Bar (Figma Node 10:2275)
          Positioned(
            bottom: 24 + MediaQuery.of(context).padding.bottom,
            child: _buildFloatingControls(),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // Document Sheet (Figma Node 10:2273)
  // Background: White, rounded: 8px, shadow: 0px 4px 24px rgba(0,0,0,0.08)
  // ==========================================
  Widget _buildDocumentSheet(MedicalRecordItem record) {
    final docUrl = record.documentUrl;
    if (!record.hasDocument || docUrl == null || docUrl.isEmpty) {
      return _buildFallbackDocumentCard(
        record,
        reason: 'No attachment URL is linked to this medical record.',
      );
    }

    if (_isLoadingDocument) {
      return const SizedBox(
        width: 358,
        height: 460,
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_documentError != null || _documentBytes == null) {
      return _buildFallbackDocumentCard(
        record,
        reason: _documentError ?? 'Unable to load original document.',
        onRetry: () => _loadDocumentBytes(record, docUrl),
      );
    }

    if (_resolvedIsPdf) {
      return SizedBox(
        width: 358,
        height: 520,
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: PdfPreview(
            build: (_) async => _documentBytes!,
            canChangeOrientation: false,
            canChangePageFormat: false,
            allowPrinting: true,
            allowSharing: true,
            useActions: false,
          ),
        ),
      );
    }

    return Container(
      width: 358,
      constraints: const BoxConstraints(minHeight: 240, maxHeight: 540),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x14000000),
            blurRadius: 24,
            offset: Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(8),
        child: Image.memory(
          _documentBytes!,
          fit: BoxFit.contain,
          errorBuilder: (context, error, stackTrace) => _buildFallbackDocumentCard(
            record,
            reason: 'Unable to render original image.',
            onRetry: () => _loadDocumentBytes(record, docUrl),
          ),
        ),
      ),
    );
  }

  Widget _buildFallbackDocumentCard(
    MedicalRecordItem record, {
    String? reason,
    VoidCallback? onRetry,
  }) {
    return Container(
      width: 358,
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Icon(
              Icons.description_outlined,
              size: 48,
              color: Color(0xFF7A7583),
            ),
            const SizedBox(height: 12),
            const Text(
              'Original document unavailable.',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191C1D),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              reason ?? record.title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF7A7583),
              ),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 14),
              ElevatedButton(
                onPressed: onRetry,
                child: const Text('Retry'),
              ),
            ],
          ],
        ),
      ),
    );
  }

  // ==========================================
  // Floating Controls Pill Bar (Figma Node 10:2275)
  // Background: rgba(248,249,250,0.95), blur: 6px, rounded: 9999px
  // ==========================================
  Widget _buildFloatingControls() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 8),
      decoration: BoxDecoration(
        color: const Color(0xF2F8F9FA), // rgba(248,249,250,0.95)
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: const Color(0x33CBC4D4), // rgba(203,196,212,0.2)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1F000000), // rgba(0,0,0,0.12)
            blurRadius: 32,
            offset: Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          // --- Group 1: Pagination (Figma Node 10:2276) ---
          // Previous Page Button (Figma Node 10:2277)
          GestureDetector(
            onTap: _currentPage > 1 ? _previousPage : null,
            behavior: HitTestBehavior.opaque,
            child: Opacity(
              opacity: _currentPage > 1 ? 1.0 : 0.3,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(
                  Icons.chevron_left_rounded,
                  size: 18,
                  color: Color(0xFF191C1D),
                ),
              ),
            ),
          ),

          // Vertical Stacked Pagination Indicator (Figma Node 10:2280, 10:2281)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  '$_currentPage',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF191C1D),
                    height: 1.1,
                  ),
                ),
                const Text(
                  '/',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF7A7583),
                    height: 1.1,
                  ),
                ),
                Text(
                  '$_totalPages',
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 11,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF7A7583),
                    height: 1.1,
                  ),
                ),
              ],
            ),
          ),

          // Next Page Button (Figma Node 10:2282)
          GestureDetector(
            onTap: _currentPage < _totalPages ? _nextPage : null,
            behavior: HitTestBehavior.opaque,
            child: Opacity(
              opacity: _currentPage < _totalPages ? 1.0 : 0.3,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: Color(0xFF191C1D),
                ),
              ),
            ),
          ),

          // Vertical Divider (Figma Node 10:2285)
          Container(
            height: 24,
            width: 0.89,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: const Color(0x80CBC4D4), // rgba(203,196,212,0.5)
          ),

          // --- Group 2: View Controls (Figma Node 10:2286) ---
          // Zoom Out Button (Figma Node 10:2287)
          GestureDetector(
            onTap: _zoomOut,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              child: const Icon(
                Icons.remove_rounded,
                size: 18,
                color: Color(0xFF191C1D),
              ),
            ),
          ),

          // Zoom Percentage Text (Figma Node 10:2290, 10:2291)
          SizedBox(
            width: 52,
            child: Text(
              '${(_zoomLevel * 100).toInt()}%',
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: Color(0xFF494552),
                letterSpacing: 0.1,
              ),
            ),
          ),

          // Zoom In Button (Figma Node 10:2292)
          GestureDetector(
            onTap: _zoomIn,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              child: const Icon(
                Icons.add_rounded,
                size: 18,
                color: Color(0xFF191C1D),
              ),
            ),
          ),

          // Vertical Divider (Figma Node 10:2295)
          Container(
            height: 24,
            width: 0.89,
            margin: const EdgeInsets.symmetric(horizontal: 14),
            color: const Color(0x80CBC4D4), // rgba(203,196,212,0.5)
          ),

          // --- Group 3: Fit / Reset Button (Figma Node 10:2296) ---
          GestureDetector(
            onTap: _resetZoom,
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 32,
              height: 32,
              alignment: Alignment.center,
              child: const Icon(
                Icons.restart_alt_rounded,
                size: 20,
                color: Color(0xFF191C1D),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
