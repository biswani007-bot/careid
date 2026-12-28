import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/services/record_view_history_service.dart';
import '../../core/services/session_service.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../data/mock_data.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';
import 'clinical_notes_parser.dart';
import 'ocr_content_formatter.dart';
import 'share_record_modal.dart';

/// Medical Record Details Screen
/// Exact Figma Source of Truth: Node 10:2057 ("Medical Record Details")
/// CAREID-AIO-FIGMA: https://www.figma.com/design/9nUU700n9WAPQAXoGT17N6/CAREID-AIO-FIGMA?node-id=10-2057&m=dev
class MedicalRecordDetailsScreen extends StatefulWidget {
  final MedicalRecordItem? recordArg;

  const MedicalRecordDetailsScreen({super.key, this.recordArg});

  @override
  State<MedicalRecordDetailsScreen> createState() =>
      _MedicalRecordDetailsScreenState();
}

class _MedicalRecordDetailsScreenState
    extends State<MedicalRecordDetailsScreen> {
  String? _authToken;
  MedicalRecordItem? _liveRecord;
  String? _loadedRecordId;
  bool _isLoadingDetail = false;
  final Set<String> _expandedRawOcrKeys = <String>{};

  @override
  void initState() {
    super.initState();
    SessionService().getAccessToken().then((t) {
      if (mounted && t != null && t.isNotEmpty) {
        setState(() => _authToken = t);
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final initial = _resolveRecord(context);
    if (initial != null &&
        initial.id.isNotEmpty &&
        _loadedRecordId != initial.id &&
        !_isLoadingDetail) {
      _loadedRecordId = initial.id;
      _fetchFullRecordDetail(initial);
    }
  }

  Future<void> _fetchFullRecordDetail(MedicalRecordItem initial) async {
    if (initial.id.isEmpty) return;
    setState(() => _isLoadingDetail = true);
    try {
      final resp = await DoctorService().getMedicalRecordDetail(initial.id);
      if (!mounted) return;
      if (resp.success && resp.data != null && resp.data!.isNotEmpty) {
        final hydrated = MedicalRecordItem.fromApiJson(
          resp.data!,
          apiBaseUrl: ApiConstants.baseUrl,
          fallbackPatientId: initial.patientId,
          fallbackPatientName: initial.patientName,
          fallbackFacility: initial.facility,
        );
        setState(() {
          _liveRecord = hydrated;
          _isLoadingDetail = false;
        });
        return;
      }
    } catch (_) {
      // Keep initial navigation record visible if detail refresh fails.
    }
    if (mounted) {
      setState(() => _isLoadingDetail = false);
    }
  }

  String _formatAddedDate(MedicalRecordItem record) {
    final raw = record.recordedAtRaw;
    if (raw != null && raw.length >= 16) {
      final parsed = DateTime.tryParse(raw)?.toLocal();
      if (parsed != null) {
        final hh = parsed.hour % 12 == 0 ? 12 : parsed.hour % 12;
        final mm = parsed.minute.toString().padLeft(2, '0');
        final ampm = parsed.hour >= 12 ? 'PM' : 'AM';
        return 'Added on ${record.date}, $hh:$mm $ampm';
      }
    }
    return 'Added on ${record.date}';
  }

  /// Dynamically resolves the MedicalRecordItem from widget prop or ModalRoute argument
  MedicalRecordItem? _resolveRecord(BuildContext context) {
    if (_liveRecord != null) return _liveRecord!;
    if (widget.recordArg != null) return widget.recordArg!;
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is MedicalRecordItem) return args;
    if (args is String) {
      try {
        return MockData.records.firstWhere((r) => r.id == args);
      } catch (_) {}
    }
    if (args is Map<String, dynamic>) {
      if (args['record'] is MedicalRecordItem) {
        return args['record'] as MedicalRecordItem;
      }
      if (args['id'] is String) {
        try {
          return MockData.records.firstWhere((r) => r.id == args['id']);
        } catch (_) {}
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final record = _resolveRecord(context);
    if (record == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FA),
        appBar: AppBar(title: const Text('Medical Record Details')),
        body: const Center(
          child: Text('Record not found or no record ID provided.'),
        ),
      );
    }
    RecordViewHistoryService.recordView(
      patientId: record.patientId,
      recordId: record.id,
      title: record.title,
      category: record.category,
      date: record.date,
    );

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
        // Figma Node 10:2057 background gradient:
        // linear-gradient(99.05deg, rgb(255, 247, 237) 0%, rgb(245, 243, 255) 50%)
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
              // Header - TopAppBar (Figma Node 10:2083)
              _buildTopAppBar(context, record),

              // Scrollable Canvas with Floating Bottom Nav
              Expanded(
                child: Stack(
                  alignment: Alignment.bottomCenter,
                  children: [
                    // Main Content Canvas (Figma Node 10:2099)
                    Positioned.fill(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 1. Document Thumbnail Preview (Figma Node 10:2101)
                            _buildDocumentPreviewCard(context, record),
                            const SizedBox(height: 24),

                            // 2. Details Header & Metadata Card (Figma Node 10:2128)
                            _buildDetailsHeaderCard(context, record),
                            const SizedBox(height: 24),

                            // 3. Clinical Notes & Findings Card (Figma Node 10:2166)
                            _buildClinicalNotesCard(context, record),
                            const SizedBox(height: 24),

                            // 3b. OCR-Extracted Document Content Card
                            _buildOcrExtractedTextCard(record),
                            const SizedBox(height: 24),

                            // 4. AI Summary / Extracted Insights (Figma Node 10:2197)
                            _buildAiInsightsCard(record),
                            const SizedBox(height: 24),

                            // 5. Related Records / Previous Reports (Figma Node 10:2222)
                            _buildRelatedRecordsCard(context),
                          ],
                        ),
                      ),
                    ),

                    // Floating Bottom Navigation Shell (Figma Node 10:2058)
                    Positioned(
                      bottom: 14 + MediaQuery.of(context).padding.bottom,
                      child: _buildBottomNav(context),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // Header - TopAppBar (Figma Node 10:2083)
  // Height: 72px, px: 24px, py: 8px, background: #F8F9FA
  // ==========================================
  Widget _buildTopAppBar(BuildContext context, MedicalRecordItem record) {
    return Container(
      height: 72,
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
          // Left Group: Back Button + Title (Node 10:2084)
          Expanded(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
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
                const SizedBox(width: 12),
                const Flexible(
                  child: Text(
                    'Record  Details',
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF28006D),
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),

          // Right Group: Share + Document + Doctor Avatar (Node 10:2090)
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Share Button (Node 10:2091)
              GestureDetector(
                onTap: () {
                  showModalBottomSheet(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => ShareRecordModal(record: record),
                  );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 36,
                  height: 34,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.share_outlined,
                    size: 20,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Document Viewer Button (Node 10:2094)
              GestureDetector(
                onTap: () {
                  Navigator.pushNamed(
                    context,
                    AppRoutes.documentViewer,
                    arguments: record,
                  );
                },
                behavior: HitTestBehavior.opaque,
                child: Container(
                  width: 32,
                  height: 32,
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.picture_as_pdf_rounded,
                    size: 18,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Doctor Profile Avatar (Node 10:2097, 10:2098)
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
                    border: Border.all(
                      color: const Color(0xFFCBC4D4),
                      width: 1,
                    ),
                  ),
                  child: const DoctorAvatarWidget(size: 36),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 1. Document Thumbnail Preview (Figma Node 10:2101)
  // Outer card: 342w x 503h, padding: 21px
  // Inner document sheet: 300w x 420h (aspectRatio: 1 / 1.4)
  // Abstract lines, 6-bar medical data chart (#006971, #BA1A1A)
  // Metadata pill: "2 Pages • PDF • 1.2 MB"
  // ==========================================
  Widget _buildDocumentPreviewCard(
    BuildContext context,
    MedicalRecordItem record,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0x33CBC4D4), // rgba(203,196,212,0.2)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        children: [
          // Document Sheet Preview Container (Node 10:2109)
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(
                context,
                AppRoutes.documentViewer,
                arguments: record,
              );
            },
            behavior: HitTestBehavior.opaque,
            child: AspectRatio(
              aspectRatio: 1 / 1.4,
              child: Container(
                width: double.infinity,
                decoration: BoxDecoration(
                  color: const Color(0xFFF3F4F6),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0x4DCBC4D4), width: 1),
                ),
                clipBehavior: Clip.antiAlias,
                child: _buildOriginalAttachmentPreview(record),
              ),
            ),
          ),
          const SizedBox(height: 16),

          // Document Metadata Pill
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFEDEEEF),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(
                    Icons.description_outlined,
                    size: 12,
                    color: Color(0xFF494552),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    record.hasDocument
                        ? [
                            if (record.originalFileName != null &&
                                record.originalFileName!.isNotEmpty)
                              record.originalFileName!,
                            record.mimeType ?? 'Attached Document',
                          ].join(' • ')
                        : 'No document attached',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                      color: Color(0xFF494552),
                      height: 1.33,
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

  Widget _buildOriginalAttachmentPreview(MedicalRecordItem record) {
    final docUrl = record.documentUrl;
    if (!record.hasDocument || docUrl == null || docUrl.isEmpty) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.description_outlined,
                size: 42,
                color: Color(0xFF7A7583),
              ),
              SizedBox(height: 10),
              Text(
                'No uploaded document attached to this record.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final lowerUrl = docUrl.toLowerCase();
    final mimeLower = (record.mimeType ?? '').toLowerCase();
    final isPdf = mimeLower.contains('pdf') || lowerUrl.endsWith('.pdf');
    if (isPdf) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(
                Icons.picture_as_pdf_rounded,
                size: 54,
                color: Color(0xFFBA1A1A),
              ),
              const SizedBox(height: 12),
              Text(
                record.originalFileName ?? record.title,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF191C1D),
                ),
              ),
              const SizedBox(height: 6),
              const Text(
                'Tap to open full PDF document',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 12,
                  color: Color(0xFF006971),
                ),
              ),
            ],
          ),
        ),
      );
    }

    final headers = (_authToken != null && _authToken!.isNotEmpty)
        ? <String, String>{'Authorization': 'Bearer $_authToken'}
        : null;
    return Image.network(
      docUrl,
      headers: headers,
      fit: BoxFit.contain,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        return const Center(child: CircularProgressIndicator());
      },
      errorBuilder: (context, error, stackTrace) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.broken_image_outlined,
                  size: 42,
                  color: Color(0xFF7A7583),
                ),
                SizedBox(height: 8),
                Text(
                  'Unable to load document preview.\nTap Open Full Document to retry.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    color: Color(0xFF494552),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  // ==========================================
  // 2. Details Header & Metadata Card (Figma Node 10:2128)
  // Title, Facility, Open Full Document, Key Metadata Grid
  // ==========================================
  Widget _buildDetailsHeaderCard(
    BuildContext context,
    MedicalRecordItem record,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0x33CBC4D4), // rgba(203,196,212,0.2)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Tag & Date Row (Node 10:2131)
          Row(
            children: [
              // Dynamic Verification / OCR Status Badge (Node 10:2132)
              Builder(
                builder: (_) {
                  final ocrUpper = (record.ocrStatus ?? '').toUpperCase();
                  final isClinicianVerified = record.isVerified == true ||
                      (record.verificationStatus ?? '').toUpperCase() == 'VERIFIED';
                  final String badgeLabel;
                  final Color badgeBg;
                  final Color badgeText;
                  if (isClinicianVerified) {
                    badgeLabel = 'VERIFIED';
                    badgeBg = const Color(0xFF76F1FF);
                    badgeText = const Color(0xFF006D76);
                  } else if (ocrUpper == 'COMPLETED') {
                    badgeLabel = 'OCR APPROVED';
                    badgeBg = const Color(0xFFD1FAE5);
                    badgeText = const Color(0xFF065F46);
                  } else if (ocrUpper == 'PENDING' || ocrUpper == 'PROCESSING') {
                    badgeLabel = 'OCR PROCESSING';
                    badgeBg = const Color(0xFFFFF4E5);
                    badgeText = const Color(0xFF92400E);
                  } else if (ocrUpper == 'FAILED') {
                    badgeLabel = 'OCR FAILED';
                    badgeBg = const Color(0xFFFFDAD6);
                    badgeText = const Color(0xFF93000A);
                  } else {
                    badgeLabel = (record.status ?? 'UNVERIFIED').toUpperCase();
                    badgeBg = const Color(0xFFE8DDFF);
                    badgeText = const Color(0xFF28006D);
                  }
                  return Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: badgeBg,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      badgeLabel,
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.6,
                        color: badgeText,
                        height: 1.33,
                      ),
                    ),
                  );
                },
              ),
              const SizedBox(width: 12),
              // Added Date (Node 10:2134)
              Expanded(
                child: Text(
                  _formatAddedDate(record),
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    letterSpacing: 0.5,
                    color: Color(0xFF494552),
                    height: 1.33,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Heading 2: Record Title (Node 10:2136, 10:2137)
          Text(
            record.title,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 32,
              fontWeight: FontWeight.w600,
              height: 1.25,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),

          // Facility Location Row (Node 10:2138)
          Row(
            children: [
              const Icon(
                Icons.apartment_rounded,
                size: 15,
                color: Color(0xFF494552),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  record.facility,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF494552),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // Button: "Open Full Document" (Node 10:2142)
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(
                context,
                AppRoutes.documentViewer,
                arguments: record,
              );
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: double.infinity,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFF006971),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000),
                    offset: Offset(0, 4),
                    blurRadius: 6,
                    spreadRadius: -1,
                  ),
                ],
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: const [
                    Icon(
                      Icons.visibility_outlined,
                      size: 18,
                      color: Colors.white,
                    ),
                    SizedBox(width: 8),
                    Text(
                      'Open Full Document',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                        height: 1.5,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),

          // Divider (Node 10:2147)
          Container(
            height: 1,
            color: const Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
            margin: const EdgeInsets.only(top: 24, bottom: 24),
          ),

          // Key Metadata Grid (Node 10:2147, 10:2148)
          // 1. ORDERING PHYSICIAN
          const Text(
            'ORDERING PHYSICIAN',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
              color: Color(0xFF494552),
              height: 1.33,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            record.doctor,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),

          // 2. DEPARTMENT
          const Text(
            'DEPARTMENT',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
              color: Color(0xFF494552),
              height: 1.33,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            record.category,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 20),

          // 3. PRIMARY DIAGNOSIS CONTEXT
          const Text(
            'PRIMARY DIAGNOSIS CONTEXT',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 12,
              fontWeight: FontWeight.w500,
              letterSpacing: 0.3,
              color: Color(0xFF494552),
              height: 1.33,
            ),
          ),
          const SizedBox(height: 6),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: (record.diagnoses.isNotEmpty
                    ? record.diagnoses
                    : [record.chiefComplaint ?? 'Not recorded'])
                .map(
                  (diag) => Container(
                    padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
                    decoration: BoxDecoration(
                      color: record.diagnoses.isNotEmpty
                          ? const Color(0xFFFFDAD6)
                          : const Color(0xFFEDEEEF),
                      borderRadius: BorderRadius.circular(9999),
                      border: Border.all(
                        color: record.diagnoses.isNotEmpty
                            ? const Color(0x33BA1A1A)
                            : const Color(0x33CBC4D4),
                        width: 1,
                      ),
                    ),
                    child: Text(
                      diag,
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        letterSpacing: 0.5,
                        color: record.diagnoses.isNotEmpty
                            ? const Color(0xFF93000A)
                            : const Color(0xFF494552),
                        height: 1.33,
                      ),
                    ),
                  ),
                )
                .toList(),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 3. Clinical Report & Notes Card (Structured OCR / Clinical View)
  // ==========================================
  Widget _buildClinicalNotesCard(
    BuildContext context,
    MedicalRecordItem record,
  ) {
    final notesSource = (record.clinicalNotes != null &&
            record.clinicalNotes!.trim().isNotEmpty)
        ? record.clinicalNotes!
        : record.summary;
    final report = ClinicalNotesParser.parse(
      notesSource,
      fallbackTitle: record.title,
      fallbackType: record.category,
      fallbackDate: record.date,
      fallbackFacility: record.facility,
      fallbackDoctor: record.doctor,
      fallbackPatientName: record.patientName ?? '',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Document Information & Patient Information Card
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x33CBC4D4), width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                offset: Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(
                    Icons.assignment_outlined,
                    size: 18,
                    color: Color(0xFF28006D),
                  ),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Document Information',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x4DCBC4D4)),
              const SizedBox(height: 12),
              _reportInfoRow('Document Title', report.documentTitle),
              if (report.documentType.isNotEmpty)
                _reportInfoRow('Document Type', report.documentType),
              if (report.documentDate.isNotEmpty)
                _reportInfoRow('Document Date', report.documentDate),
              if (report.facility.isNotEmpty)
                _reportInfoRow('Facility / Provider', report.facility),
              if (report.prescribingDoctor.isNotEmpty &&
                  report.prescribingDoctor.toLowerCase() != 'not recorded')
                _reportInfoRow('Prescribing Doctor', report.prescribingDoctor),
              if (report.patientName.isNotEmpty ||
                  report.patientDob.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Divider(height: 1, color: Color(0x4DCBC4D4)),
                const SizedBox(height: 12),
                const Text(
                  'Patient Information',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 8),
                if (report.patientName.isNotEmpty)
                  _reportInfoRow('Patient Name', report.patientName),
                if (report.patientDob.isNotEmpty)
                  _reportInfoRow('Date of Birth', report.patientDob),
              ],
            ],
          ),
        ),

        // Medications Section (when present)
        if (report.medications.isNotEmpty) ...[
          const SizedBox(height: 18),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(color: const Color(0x33CBC4D4), width: 1),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  offset: Offset(0, 2),
                  blurRadius: 4,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.medication_outlined,
                      size: 18,
                      color: Color(0xFF006971),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Medications (${report.medications.length})',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF191C1D),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                const Divider(height: 1, color: Color(0x4DCBC4D4)),
                const SizedBox(height: 12),
                ...report.medications.map(_buildMedicationCard),
              ],
            ),
          ),
        ],

        // Clinical Notes Section
        const SizedBox(height: 18),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: const Color(0x33CBC4D4), width: 1),
            boxShadow: const [
              BoxShadow(
                color: Color(0x0D000000),
                offset: Offset(0, 2),
                blurRadius: 4,
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.notes_rounded, size: 18, color: Color(0xFF191C1D)),
                  SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Clinical Notes',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1, color: Color(0x4DCBC4D4)),
              const SizedBox(height: 12),
              if (report.findings.isNotEmpty)
                _buildClinicalSubSection('Findings', report.findings),
              if (report.diagnosis.isNotEmpty)
                _buildClinicalSubSection('Diagnosis', report.diagnosis),
              if (report.observations.isNotEmpty)
                _buildClinicalSubSection('Observations', report.observations),
              if (report.treatmentInstructions.isNotEmpty)
                _buildClinicalSubSection(
                  'Treatment Instructions',
                  report.treatmentInstructions,
                ),
              if (report.narrativeText.isNotEmpty) ...[
                Text(
                  report.narrativeText,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    color: Color(0xFF494552),
                    height: 1.55,
                  ),
                ),
                const SizedBox(height: 10),
              ],
              if (report.otherFields.isNotEmpty) ...[
                if (report.findings.isNotEmpty ||
                    report.diagnosis.isNotEmpty ||
                    report.observations.isNotEmpty ||
                    report.treatmentInstructions.isNotEmpty ||
                    report.narrativeText.isNotEmpty)
                  const SizedBox(height: 6),
                ...report.otherFields.map(
                  (f) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          flex: 2,
                          child: Text(
                            f.label,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF494552),
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          flex: 3,
                          child: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              Text(
                                f.value,
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 13,
                                  color: Color(0xFF191C1D),
                                ),
                              ),
                              if (f.isUncertain)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 6,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFF4E5),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: const Text(
                                    'Uncertain OCR',
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF92400E),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
              if (!report.hasClinicalSections && report.medications.isEmpty)
                const Text(
                  'No additional clinical notes recorded for this entry.',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    color: Color(0xFF7A7583),
                  ),
                ),

              // Existing Addendums (if any)
              if (record.addendums.isNotEmpty) ...[
                const SizedBox(height: 16),
                const Text(
                  'Appended Addendums:',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 8),
                ...record.addendums.map(
                  (addendum) => Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF8F9FA),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: const Color(0x33CBC4D4),
                          width: 1,
                        ),
                      ),
                      child: Text(
                        addendum,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontStyle: FontStyle.italic,
                          color: Color(0xFF494552),
                        ),
                      ),
                    ),
                  ),
                ),
              ],

              // Divider
              Container(
                height: 1,
                color: const Color(0x4DCBC4D4),
                margin: const EdgeInsets.only(top: 16, bottom: 12),
              ),

              // Add Addendum Action Button
              Align(
                alignment: Alignment.centerRight,
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.addAddendum,
                      arguments: record,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.add_circle_outline_rounded,
                          size: 20,
                          color: Color(0xFF28006D),
                        ),
                        SizedBox(width: 8),
                        Text(
                          'Add Addendum',
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Color(0xFF28006D),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _reportInfoRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Text(
              label,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
              ),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            flex: 3,
            child: Text(
              value,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191C1D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClinicalSubSection(String title, String body) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            body,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              color: Color(0xFF494552),
              height: 1.5,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMedicationCard(ParsedMedication med) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFE6E0EE)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Text(
                  med.strength.isNotEmpty
                      ? '${med.name} (${med.strength})'
                      : med.name,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF28006D),
                  ),
                ),
              ),
              if (med.isUncertain)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF4E5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'Uncertain OCR',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF92400E),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          if (med.dosageSummary.isNotEmpty)
            _reportInfoRow('Dosage', med.dosageSummary),
          if (med.route.isNotEmpty) _reportInfoRow('Route', med.route),
          if (med.frequency.isNotEmpty)
            _reportInfoRow('Frequency', med.frequency),
          if (med.duration.isNotEmpty) _reportInfoRow('Duration', med.duration),
          if (med.quantity.isNotEmpty) _reportInfoRow('Quantity', med.quantity),
          if (med.refills.isNotEmpty) _reportInfoRow('Refills', med.refills),
          if (med.instructions.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              'Instructions: ${med.instructions}',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
                height: 1.45,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBulletItem(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            '• ',
            style: TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Color(0xFF494552),
            ),
          ),
          Expanded(
            child: Text(
              text,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                color: Color(0xFF494552),
                height: 1.5,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 3b. OCR-Extracted Document Content Card
  // ==========================================
  Widget _buildOcrExtractedTextCard(MedicalRecordItem record) {
    final ocrAttachments = record.attachments.where((att) {
      final hasStatus = att['ocrStatus'] != null && att['ocrStatus'].toString().trim().isNotEmpty;
      final hasText = att['ocrText'] != null && att['ocrText'].toString().trim().isNotEmpty;
      final hasFields = att['ocrExtractedFields'] is List && (att['ocrExtractedFields'] as List).isNotEmpty;
      return hasStatus || hasText || hasFields;
    }).toList();

    final hasTopLevel = (record.ocrStatus != null && record.ocrStatus!.trim().isNotEmpty) ||
        (record.ocrText != null && record.ocrText!.trim().isNotEmpty) ||
        record.ocrExtractedFields.isNotEmpty;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0x33CBC4D4),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.document_scanner_outlined,
                size: 18,
                color: Color(0xFF28006D),
              ),
              const SizedBox(width: 8),
              const Expanded(
                child: Text(
                  'OCR-Extracted Document Text',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF191C1D),
                    height: 1.5,
                  ),
                ),
              ),
              if (_isLoadingDetail)
                const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
            ],
          ),
          const SizedBox(height: 12),
          if (ocrAttachments.isNotEmpty)
            ...ocrAttachments.asMap().entries.map((entry) {
              final idx = entry.key;
              final att = entry.value;
              final key = att['id']?.toString() ?? 'att_$idx';
              final fileName = att['originalName']?.toString() ??
                  att['fileName']?.toString() ??
                  'Attachment ${idx + 1}';
              final status = att['ocrStatus']?.toString();
              final rawText = att['ocrText']?.toString();
              final conf = att['ocrConfidence'] is num
                  ? (att['ocrConfidence'] as num).toDouble()
                  : null;
              final fields = att['ocrExtractedFields'] is List
                  ? (att['ocrExtractedFields'] as List)
                      .whereType<Map>()
                      .map((e) => Map<String, dynamic>.from(e))
                      .toList()
                  : const <Map<String, dynamic>>[];

              return Padding(
                padding: EdgeInsets.only(top: idx == 0 ? 0 : 16),
                child: _buildOcrAttachmentBlock(
                  sectionKey: key,
                  title: ocrAttachments.length > 1 ? fileName : null,
                  ocrStatus: status,
                  rawText: rawText,
                  clinicalNotes: record.clinicalNotes,
                  confidence: conf,
                  extractedFields: fields,
                ),
              );
            })
          else if (hasTopLevel)
            _buildOcrAttachmentBlock(
              sectionKey: record.ocrJobId ?? record.id,
              title: null,
              ocrStatus: record.ocrStatus,
              rawText: record.ocrText,
              clinicalNotes: record.clinicalNotes,
              confidence: record.ocrConfidence,
              extractedFields: record.ocrExtractedFields,
            )
          else
            const Text(
              'OCR text is not available for this document.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF7A7583),
                height: 1.5,
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOcrAttachmentBlock({
    required String sectionKey,
    String? title,
    String? ocrStatus,
    String? rawText,
    String? clinicalNotes,
    double? confidence,
    List<Map<String, dynamic>> extractedFields = const [],
  }) {
    final normalizedStatus = (ocrStatus ?? '').toUpperCase().trim();
    final trimmedRaw = (rawText ?? '').trim();
    final isExpanded = _expandedRawOcrKeys.contains(sectionKey);
    final parsedContent = OcrContentFormatter.parseFromSources(
      extractedFields: extractedFields,
      rawOcrText: rawText,
      rawClinicalNotes: clinicalNotes,
    );

    Widget statusChip() {
      if (normalizedStatus.isEmpty) return const SizedBox.shrink();
      Color bg;
      Color fg;
      String label;
      switch (normalizedStatus) {
        case 'COMPLETED':
          bg = const Color(0xFFD1FAE5);
          fg = const Color(0xFF065F46);
          label = 'COMPLETED';
          break;
        case 'PENDING':
        case 'PROCESSING':
          bg = const Color(0xFFFFF4E5);
          fg = const Color(0xFF92400E);
          label = normalizedStatus;
          break;
        case 'FAILED':
          bg = const Color(0xFFFFDAD6);
          fg = const Color(0xFF93000A);
          label = 'FAILED';
          break;
        default:
          bg = const Color(0xFFEDEEEF);
          fg = const Color(0xFF494552);
          label = normalizedStatus;
      }
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 10,
            fontWeight: FontWeight.w700,
            letterSpacing: 0.4,
            color: fg,
          ),
        ),
      );
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: const Color(0x33CBC4D4), width: 1),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (title != null || normalizedStatus.isNotEmpty || confidence != null) ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                if (title != null)
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF28006D),
                    ),
                  ),
                statusChip(),
                if (confidence != null)
                  Text(
                    '${(confidence <= 1 ? confidence * 100 : confidence).toStringAsFixed(0)}% confidence',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 11,
                      color: Color(0xFF7A7583),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
          ],
          if (normalizedStatus == 'PENDING' || normalizedStatus == 'PROCESSING')
            const Text(
              'OCR extraction is currently in progress. Please check back shortly.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF92400E),
                height: 1.5,
              ),
            )
          else if (normalizedStatus == 'FAILED')
            const Text(
              'OCR extraction failed for this document. Please view the original uploaded file above.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF93000A),
                height: 1.5,
              ),
            )
          else ...[
            if (!parsedContent.isEmpty) ...[
              StructuredOcrContentView(content: parsedContent),
              if (trimmedRaw.isNotEmpty) const SizedBox(height: 12),
            ],
            if (trimmedRaw.isNotEmpty) ...[
              InkWell(
                onTap: () {
                  setState(() {
                    if (isExpanded) {
                      _expandedRawOcrKeys.remove(sectionKey);
                    } else {
                      _expandedRawOcrKeys.add(sectionKey);
                    }
                  });
                },
                borderRadius: BorderRadius.circular(6),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Text(
                        isExpanded
                            ? 'Hide Original OCR Text'
                            : 'View Original OCR Text',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF5B14B8),
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        isExpanded
                            ? Icons.keyboard_arrow_up_rounded
                            : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: const Color(0xFF5B14B8),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 6),
              if (isExpanded)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0x33CBC4D4), width: 1),
                  ),
                  child: SelectableText(
                    trimmedRaw,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      color: Color(0xFF494552),
                      height: 1.55,
                    ),
                  ),
                ),
            ] else if (parsedContent.isEmpty)
              const Text(
                'OCR text is not available for this document.',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF7A7583),
                  height: 1.5,
                ),
              ),
          ],
        ],
      ),
    );
  }

  // ==========================================
  // 4. AI Extracted Insights Card (Figma Node 10:2197)
  // ==========================================
  Widget _buildAiInsightsCard(MedicalRecordItem record) {
    final insights = record.aiInsights?.trim();
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: const Color(0x0D3F1D8B),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0x333F1D8B), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.auto_awesome_rounded,
                size: 18,
                color: Color(0xFF28006D),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'AI Extracted Insights',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (insights != null && insights.isNotEmpty)
            SelectableText(
              insights,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF494552),
                height: 1.55,
              ),
            )
          else
            const Text(
              'No AI analysis available for this record.',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF7A7583),
              ),
            ),
        ],
      ),
    );
  }

  // ==========================================
  // 5. Related Records / Previous Reports Card (Figma Node 10:2222)
  // ==========================================
  Widget _buildRelatedRecordsCard(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(25),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color(0x33CBC4D4), // rgba(203,196,212,0.2)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header (Node 10:2223)
          const Text(
            'Previous Reports',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.5,
            ),
          ),
          const SizedBox(height: 16),

          FutureBuilder<List<ViewedRecordEntry>>(
            future: RecordViewHistoryService.getPreviousReports(
              patientId: _resolveRecord(context)!.patientId,
              excludeRecordId: _resolveRecord(context)!.id,
            ),
            builder: (context, snapshot) {
              final items = snapshot.data ?? [];
              if (items.isEmpty) {
                return const Text(
                  'No previous reports available.',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    color: Color(0xFF7A7583),
                  ),
                );
              }
              return Column(
                children: items.take(5).map((entry) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _buildPreviousReportItem(
                      context: context,
                      title: entry.title,
                      date: entry.date.isNotEmpty ? entry.date : entry.category,
                      record: MedicalRecordItem(
                        id: entry.recordId,
                        patientId: _resolveRecord(context)!.patientId,
                        title: entry.title,
                        category: entry.category,
                        date: entry.date,
                        doctor: 'Not recorded',
                        facility: 'Not recorded',
                        summary: '',
                      ),
                    ),
                  );
                }).toList(),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildPreviousReportItem({
    required BuildContext context,
    required String title,
    required String date,
    required MedicalRecordItem record,
  }) {
    return GestureDetector(
      onTap: () {
        Navigator.pushNamed(
          context,
          AppRoutes.medicalRecordDetails,
          arguments: record,
        );
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(borderRadius: BorderRadius.circular(8)),
        child: Row(
          children: [
            // File Icon Box (Node 10:2227)
            Container(
              width: 40,
              height: 40,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: const Color(0xFFE1E3E4),
                borderRadius: BorderRadius.circular(4),
              ),
              child: const Icon(
                Icons.description_outlined,
                size: 20,
                color: Color(0xFF494552),
              ),
            ),
            const SizedBox(width: 12),

            // Title & Date (Node 10:2230)
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                      color: Color(0xFF191C1D),
                      height: 1.5,
                    ),
                  ),
                  Text(
                    date,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      letterSpacing: 0.5,
                      color: Color(0xFF494552),
                      height: 1.33,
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

  // ==========================================
  // Floating Bottom Navigation Shell (Figma Node 10:2058)
  // Width: 351px, Height: 82px, Rounded: 9999px
  // ==========================================
  Widget _buildBottomNav(BuildContext context) {
    return Container(
      width: 351,
      height: 82,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: const Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A000000), // rgba(0,0,0,0.1)
            offset: Offset(0, 20),
            blurRadius: 25,
            spreadRadius: -5,
          ),
          BoxShadow(
            color: Color(0x1A000000),
            offset: Offset(0, 8),
            blurRadius: 10,
            spreadRadius: -6,
          ),
        ],
      ),
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceAround,
            children: [
              // 1. Home (Node 10:2081, 10:2082)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.dashboard,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.grid_view_rounded,
                        size: 20,
                        color: Color(0xFF006D76),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Home',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF006D76),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 2. Patients (Node 10:2075)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.patientDirectory,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: const Color(0xFF76F1FF), // Cyan active pill
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: const [
                          Icon(
                            Icons.people_outline_rounded,
                            size: 18,
                            color: Color(0xFF494552),
                          ),
                          SizedBox(height: 1),
                          Text(
                            'Patients',
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 10,
                              fontWeight: FontWeight.normal,
                              color: Color(0xFF494552),
                              height: 1.5,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),

              // Spacer for Center Action Button
              const SizedBox(width: 56),

              // 4. Schedule (Node 10:2060)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.appointmentsOverview,
                    );
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.calendar_today_outlined,
                        size: 18,
                        color: Color(0xFF494552),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Schedule',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.normal,
                          color: Color(0xFF494552),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 5. Profile (Node 10:2065)
              Expanded(
                child: GestureDetector(
                  onTap: () {
                    Navigator.pushNamed(context, AppRoutes.doctorProfile);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Icon(
                        Icons.person_outline_rounded,
                        size: 18,
                        color: Color(0xFF494552),
                      ),
                      SizedBox(height: 2),
                      Text(
                        'Profile',
                        style: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 10,
                          fontWeight: FontWeight.normal,
                          color: Color(0xFF494552),
                          height: 1.5,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),

          // Center Action Button (Node 10:2070, 10:2071)
          Positioned(
            top: -24,
            child: GestureDetector(
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.cameraPermission);
              },
              child: Container(
                width: 64,
                height: 64,
                decoration: BoxDecoration(
                  color: const Color(0xFF5B14B8),
                  shape: BoxShape.circle,
                  border: Border.all(color: const Color(0xFFF8F9FF), width: 4),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x40000000), // rgba(0,0,0,0.25)
                      offset: Offset(0, 25),
                      blurRadius: 50,
                      spreadRadius: -12,
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(
                    Icons.qr_code_scanner_rounded,
                    color: Colors.white,
                    size: 26,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
