import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/localization/app_locale_manager.dart';
import '../../../../core/routing/app_routes.dart';
import '../../../../core/session/session_manager.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import '../../../../core/utils/document_picker_helper.dart';

import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/data/records_sync_tracker.dart';

import '../models/record_detail_data.dart';
import '../widgets/record_delete_helper.dart';
import '../widgets/records_filter_modal.dart';
import '../../../../core/state/app_data_sync_manager.dart';

/// Page 27: Dental Records
/// Figma node: 20:21111
/// Canvas: Careid patient app (x: 12384, y: 0, width: 390, height: 862)
///
/// Features:
/// - Fixed Frosted Top App Bar ("Dental Records", back navigation, action buttons)
/// - Encrypted CareID Banner (Total Records: 2, Last Sync: 12m, Live)
/// - Search records and Filter bar
/// - Horizontal Category Pills (All Records, Lab Reports, Prescriptions, Vision, Vaccinations)
/// - Recent History Section with Timeline items:
///   1. Dental Panoramic X-Ray (City Dental Care, Dr. Michael Vance, View Imaging -> DentalRecordDetailPage)
///   2. RCT Prescription (City Dental Care, Dr. Richard Malouf, View Document)
/// - Floating Action Button (+ FAB in #006971)
/// - Docked unified CareID Bottom Navigation Bar
class DentalRecordsPage extends StatefulWidget {
  const DentalRecordsPage({super.key});

  @override
  State<DentalRecordsPage> createState() => _DentalRecordsPageState();
}

class _DentalRecordsPageState extends State<DentalRecordsPage> {
  int _selectedCategoryIndex = 0;
  final List<String> _categories = [
    'All Records',
    'Lab Reports',
    'Prescriptions',
    'Immunizations',
  ];

  List<RecordDetailData> get _domainRecords => _backendRecords.where((rec) {
    if (rec.effectiveIsFamilySupportingDocument) return false;
    final catUpper = rec.category.toUpperCase();
    if (catUpper == 'PET' ||
        catUpper.startsWith('PET_') ||
        catUpper.contains('VETERINAR')) {
      return false;
    }
    return catUpper.contains('DENT') ||
        rec.attachments.any(
          (a) => (a.category ?? '').toUpperCase().startsWith('DENTAL'),
        );
  }).toList();

  RecordsFilterOptions _filterOptions = const RecordsFilterOptions();

  List<RecordDetailData> get _filteredRecords {
    final selectedCat = _categories[_selectedCategoryIndex];
    final q = _searchController.text.trim().toLowerCase();
    final filtered = _domainRecords.where((rec) {
      if (!rec.matchesSubcategoryFilter(selectedCat)) return false;
      if (!matchesRecordsStatusFilter(rec, _filterOptions)) return false;
      if (q.isEmpty) return true;
      return rec.title.toLowerCase().contains(q) ||
          rec.providerName.toLowerCase().contains(q) ||
          rec.providerClinic.toLowerCase().contains(q) ||
          rec.primaryDiagnosis.toLowerCase().contains(q);
    }).toList();
    return applyRecordsSort(filtered, _filterOptions);
  }

  final TextEditingController _searchController = TextEditingController();
  List<RecordDetailData> _backendRecords = [];
  final Set<String> _deletingRecordIds = {};

  Future<void> _handleDeleteRecord(RecordDetailData rec) async {
    final ocrJobId = rec.ocrJobId ?? '';
    final deleteKey = rec.id.isNotEmpty ? rec.id : ocrJobId;
    if (deleteKey.isEmpty || _deletingRecordIds.contains(deleteKey)) return;
    setState(() => _deletingRecordIds.add(deleteKey));
    final deleted = await confirmAndDeleteRecord(
      context: context,
      onConfirmDelete: () =>
          HealthRecordsService.instance.deleteRecordOrOcrJob(rec),
    );
    if (!mounted) return;
    setState(() {
      _deletingRecordIds.remove(deleteKey);
      if (deleted) {
        _backendRecords.removeWhere(
          (r) =>
              (rec.id.isNotEmpty && r.id == rec.id) ||
              (ocrJobId.isNotEmpty && (r.ocrJobId ?? '') == ocrJobId),
        );
        HealthRecordsService.instance.setCachedRecords(
          _currentCacheKey(),
          _backendRecords,
        );
      }
    });
    if (deleted) {
      DemoPatientProfileStore.instance.loadDashboardFromBackend();
      AppDataSyncManager.instance.notifyRecordsUpdated();
      await _loadRecords();
    }
  }
  bool _isLoading = false;
  bool _isRefreshing = false;
  bool _isLoadingFuture = false;
  String? _loadError;

  String _currentCacheKey() {
    final uid = SessionManager.instance.userId;
    final pid = SessionManager.instance.patientId;
    if (uid.isEmpty && pid.isEmpty) return '';
    return 'dental:$uid:$pid';
  }

  @override
  void initState() {
    super.initState();
    final cached = HealthRecordsService.instance.getCachedRecords(
      _currentCacheKey(),
    );
    if (cached != null) {
      _backendRecords = List<RecordDetailData>.from(cached);
    } else if (!HealthRecordsService.isTestMode) {
      _isLoading = true;
    }
    RecordsSyncTracker.instance.loadPersistedSync(RecordsSyncTracker.datasetDental);
    _loadRecords();
    AppDataSyncManager.instance.recordsTick.addListener(_onRecordsTick);
  }

  void _onRecordsTick() {
    if (mounted) {
      RecordsSyncTracker.instance.loadPersistedSync(RecordsSyncTracker.datasetDental);
    _loadRecords();
    }
  }

  List<RecordDetailData> _mergeAndSort(
    List<RecordDetailData> base,
    List<Map<String, dynamic>>? ocrJobs, {
    bool baseLoaded = true,
  }) {
    final combined = <RecordDetailData>[];
    final seenRecordIds = <String>{};
    final seenOcrJobIds = <String>{};
    final seenAttachmentIds = <String>{};

    for (final r in base) {
      if (HealthRecordsService.instance.isRecordDeleted(r.id) ||
          HealthRecordsService.instance.isOcrJobDeleted(r.ocrJobId)) {
        continue;
      }
      if (r.id.isNotEmpty && !seenRecordIds.add(r.id)) {
        continue;
      }
      final rOcrJobId = r.ocrJobId ?? '';
      if (rOcrJobId.isNotEmpty && !seenOcrJobIds.add(rOcrJobId)) {
        continue;
      }
      for (final att in r.attachments) {
        if (att.id != null && att.id!.isNotEmpty) {
          seenAttachmentIds.add(att.id!);
        }
      }
      combined.add(r);
    }

    if (ocrJobs != null) {
      for (final job in ocrJobs) {
        final jobId = job['id']?.toString() ?? '';
        final pubId = job['publishedMedicalRecordId']?.toString() ?? '';
        final attId = job['medicalAttachmentId']?.toString() ?? '';
        if (jobId.isNotEmpty &&
            (HealthRecordsService.instance.isOcrJobDeleted(jobId) ||
                !seenOcrJobIds.add(jobId))) {
          continue;
        }
        if (pubId.isNotEmpty &&
            (seenRecordIds.contains(pubId) ||
                HealthRecordsService.instance.isRecordDeleted(pubId) ||
                baseLoaded)) {
          continue;
        }
        if (attId.isNotEmpty && seenAttachmentIds.contains(attId)) {
          continue;
        }
        final mapped = RecordDetailData.fromOcrJobJson(job);
        if (mapped != null && mapped.category.toUpperCase() == 'DENTAL') {
          if (attId.isNotEmpty) seenAttachmentIds.add(attId);
          combined.add(mapped);
        }
      }
    }
    combined.sort((a, b) {
      final da =
          a.sortTimestamp ??
          DateTime.tryParse(a.recordDate) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          b.sortTimestamp ??
          DateTime.tryParse(b.recordDate) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return combined;
  }

  Future<void> _loadRecords() async {
    if (HealthRecordsService.isTestMode || _isLoadingFuture) return;
    _isLoadingFuture = true;
    final keyAtStart = _currentCacheKey();
    if (mounted) {
      setState(() {
        _isLoading = _backendRecords.isEmpty;
        _isRefreshing = _backendRecords.isNotEmpty;
        _loadError = null;
      });
    }
    try {
      final resFuture = HealthRecordsService.instance.getDentalRecords();
      final uploadsFuture = HealthRecordsService.instance.getMyOcrUploads();
      final res = await resFuture;
      if (!mounted || _currentCacheKey() != keyAtStart) return;
      if (res.isSuccess) {
        await RecordsSyncTracker.instance.recordSyncSuccess(
          RecordsSyncTracker.datasetDental,
        );
        final base = res.data ?? const <RecordDetailData>[];
        final initial = _mergeAndSort(base, null);
        setState(() {
          _backendRecords = initial;
          _isLoading = false;
          _isRefreshing = true;
        });

        final uploadsRes = await uploadsFuture;
        if (!mounted || _currentCacheKey() != keyAtStart) return;
        final combined = _mergeAndSort(
          base,
          uploadsRes.isSuccess ? uploadsRes.data : null,
        );
        HealthRecordsService.instance.setCachedRecords(
          _currentCacheKey(),
          combined,
        );
        DemoPatientProfileStore.instance.updateRecordCounts(
          dental: combined.length,
        );
        setState(() {
          _backendRecords = combined;
          _isLoading = false;
          _isRefreshing = false;
        });
      } else {
        setState(() {
          if (_backendRecords.isEmpty) {
            _loadError =
                res.errorMessage ??
                'Unable to load dental records. Please tap Retry.';
          }
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } catch (e) {
      debugPrint('[DentalRecordsPage] Failed to load records: $e');
      if (mounted) {
        setState(() {
          if (_backendRecords.isEmpty) {
            _loadError =
                'Unable to load dental records right now. Please tap Retry.';
          }
          _isLoading = false;
          _isRefreshing = false;
        });
      }
    } finally {
      _isLoadingFuture = false;
    }
  }

  @override
  void dispose() {
    AppDataSyncManager.instance.recordsTick.removeListener(_onRecordsTick);
    _searchController.dispose();
    super.dispose();
  }

  void _navigateToDentalDetail() {
    Navigator.of(context).pushNamed(AppRoutes.dentalRecordDetail);
  }

  Future<void> _navigateToUploadDentalRecord() async {
    await Navigator.of(context).pushNamed(
      AppRoutes.uploadMedicalRecord,
      arguments: const {
        'category': 'DENTAL',
        'subCategory': 'Lab Report',
      },
    );
    if (mounted) {
      await _loadRecords();
    }
  }

  void _showNewRecordModal() {
    showModalBottomSheet(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Add Dental Record',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: const Color(0xFF28006D),
                ),
              ),
              const SizedBox(height: 16),
              ListTile(
                leading: const Icon(
                  Icons.panorama_photosphere_select_rounded,
                  color: Color(0xFF00696B),
                ),
                title: Text(
                  'Import Panoramic X-Ray',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Pick X-Ray image or PDF',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final res = await DocumentPickerHelper.instance
                      .pickDocument();
                  if (!mounted) return;
                  if (res.isCancelled) return;
                  if (res.errorMessage != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.errorMessage!),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                    return;
                  }
                  if (res.document != null) {
                    Navigator.of(context).pushNamed(
                      AppRoutes.uploadMedicalRecord,
                      arguments: {
                        'fileBytes': res.document!.bytes,
                        'filename': res.document!.name,
                        'mimeType': res.document!.mimeType,
                        'category': 'DENTAL',
                        'subCategory': 'Dental X-Ray',
                        'title': 'Dental Panoramic X-Ray',
                      },
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.camera_alt_outlined,
                  color: Color(0xFF00696B),
                ),
                title: Text(
                  'Capture Dental Document',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Scan via live device camera',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final res = await DocumentPickerHelper.instance
                      .captureFromCamera();
                  if (!mounted) return;
                  if (res.isCancelled) return;
                  if (res.errorMessage != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.errorMessage!),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                    return;
                  }
                  if (res.document != null) {
                    Navigator.of(context).pushNamed(
                      AppRoutes.uploadMedicalRecord,
                      arguments: {
                        'fileBytes': res.document!.bytes,
                        'filename': res.document!.name,
                        'mimeType': res.document!.mimeType,
                        'category': 'DENTAL',
                        'subCategory': 'Dental Report',
                        'title': 'Dental Examination Scan',
                      },
                    );
                  }
                },
              ),
              ListTile(
                leading: const Icon(
                  Icons.description_outlined,
                  color: Color(0xFF28006D),
                ),
                title: Text(
                  'Upload Dental Exam Report',
                  style: GoogleFonts.plusJakartaSans(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                subtitle: Text(
                  'Select PDF document',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    color: Colors.grey.shade600,
                  ),
                ),
                onTap: () async {
                  Navigator.pop(context);
                  final res = await DocumentPickerHelper.instance.pickDocument(
                    allowedExtensions: ['pdf'],
                  );
                  if (!mounted) return;
                  if (res.isCancelled) return;
                  if (res.errorMessage != null) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(res.errorMessage!),
                        backgroundColor: Colors.red.shade700,
                      ),
                    );
                    return;
                  }
                  if (res.document != null) {
                    Navigator.of(context).pushNamed(
                      AppRoutes.uploadMedicalRecord,
                      arguments: {
                        'fileBytes': res.document!.bytes,
                        'filename': res.document!.name,
                        'mimeType': res.document!.mimeType,
                        'category': 'DENTAL',
                        'subCategory': 'Dental Report',
                        'title': 'Dental Examination Report',
                      },
                    );
                  }
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Scrollable Content
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadRecords,
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.only(
                  top: 72,
                  bottom: 24,
                  left: 16,
                  right: 16,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // CareID Encrypted Status Banner (Figma node 20:21113)
                    _buildVaultStatusBanner(),

                    const SizedBox(height: 20),

                    // Search and Filter Bar (Figma node 20:21142)
                    _buildSearchAndFilterBar(),

                    const SizedBox(height: 20),

                    // Category Filter Chips (Figma node 20:21152)
                    _buildCategoryChips(),

                    const SizedBox(height: 24),

                    // Health Timeline Section: Recent History (Figma node 20:21165)
                    _buildRecentHistoryHeader(),

                    const SizedBox(height: 14),

                    if (_loadError != null &&
                        _backendRecords.isNotEmpty &&
                        !_isLoading) ...[
                      Container(
                        margin: const EdgeInsets.only(bottom: 14),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFEDED),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: const Color(0xFFF5C2C2)),
                        ),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.error_outline,
                              color: Color(0xFFBA1A1A),
                              size: 20,
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                _loadError!,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  color: const Color(0xFFBA1A1A),
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: _loadRecords,
                              child: const Text('Retry'),
                            ),
                          ],
                        ),
                      ),
                    ],

                    if (_isRefreshing && !_isLoading)
                      const Padding(
                        padding: EdgeInsets.only(bottom: 10),
                        child: LinearProgressIndicator(
                          minHeight: 2,
                          color: Color(0xFF28006D),
                          backgroundColor: Color(0xFFE8DDFF),
                        ),
                      ),

                    if (_isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 20),
                        child: Center(
                          child: CircularProgressIndicator(
                            color: Color(0xFF28006D),
                          ),
                        ),
                      )
                    else if (_loadError != null && _backendRecords.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _loadError!,
                                textAlign: TextAlign.center,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: const Color(0xFFBA1A1A),
                                ),
                              ),
                              const SizedBox(height: 12),
                              ElevatedButton.icon(
                                onPressed: _loadRecords,
                                icon: const Icon(Icons.refresh, size: 18),
                                label: const Text('Retry'),
                              ),
                            ],
                          ),
                        ),
                      )
                    // Live Backend Records
                    else if (_filteredRecords.isNotEmpty) ...[
                      ..._filteredRecords.map(
                        (rec) => Padding(
                          padding: const EdgeInsets.only(bottom: 14),
                          child: _buildRecordArticle(
                            tag: rec.category.toUpperCase(),
                            tagBgColor: const Color(0xFFE8DDFF),
                            tagTextColor: const Color(0xFF4F319C),
                            date: rec.recordDate,
                            title: rec.title,
                            clinic: rec.hospital,
                            doctor: rec.doctorName,
                            statusBadgeLabel:
                                rec.ocrUploadStatus ??
                                rec.verificationBadgeLabel,
                            actionLabel: rec.isOcrPendingItem
                                ? 'View Scan'
                                : 'View Details',
                            onDelete: (rec.id.isNotEmpty || (rec.ocrJobId ?? '').isNotEmpty)
                                ? () => _handleDeleteRecord(rec)
                                : null,
                            isDeleting: _deletingRecordIds.contains(
                              rec.id.isNotEmpty ? rec.id : (rec.ocrJobId ?? ''),
                            ),
                            onTap: () {
                              if (rec.isOcrPendingItem &&
                                  rec.id.isEmpty &&
                                  rec.attachments.isNotEmpty) {
                                final att = rec.attachments.first;
                                Navigator.of(context).pushNamed(
                                  AppRoutes.documentViewer,
                                  arguments: {
                                    'title': rec.title,
                                    'fileUrl': att.fileUrl,
                                    'attachmentId': att.id,
                                    'mimeType': att.mimeType,
                                  },
                                );
                                return;
                              }
                              Navigator.of(context).pushNamed(
                                AppRoutes.dentalRecordDetail,
                                arguments: rec,
                              );
                            },
                          ),
                        ),
                      ),
                    ] else if (_domainRecords.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: Text(
                            'No matching dental records for the selected filter.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              color: const Color(0xFF5D576B),
                            ),
                          ),
                        ),
                      ),
                    ] else if (HealthRecordsService.isTestMode) ...[
                      // Record 1: Dental Panoramic X-Ray (Test mode only)
                      _buildRecordArticle(
                        tag: 'DENTAL RECORD',
                        tagBgColor: const Color(0xFFE8DDFF),
                        tagTextColor: const Color(0xFF4F319C),
                        date: 'Oct 12, 2023',
                        title: 'Dental Panoramic X-Ray',
                        clinic: 'City Dental Care',
                        doctor: 'Dr. Michael Vance',
                        actionLabel: 'View Imaging',
                        onTap: _navigateToDentalDetail,
                      ),
                      const SizedBox(height: 14),
                      // Record 2: RCT Prescription (Test mode only)
                      _buildRecordArticle(
                        tag: 'PRESCRIPTION',
                        tagBgColor: const Color(0xFFE8DDFF),
                        tagTextColor: const Color(0xFF4F319C),
                        date: 'Sep 30, 2023',
                        title: 'RCT Prescription',
                        clinic: 'City Dental Care',
                        doctor: 'Dr. Richard Malouf',
                        actionLabel: 'View Document',
                        onTap: () {
                          Navigator.of(context).pushNamed(
                            AppRoutes.documentViewer,
                            arguments: 'RCT Prescription.pdf',
                          );
                        },
                      ),
                    ] else ...[
                      // Honest Empty State
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 36),
                        child: Center(
                          child: Column(
                            children: [
                              const Icon(
                                Icons.medical_services_outlined,
                                size: 40,
                                color: Color(0xFF7A7583),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                'No dental records found in your vault',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF0B1C30),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                'Tap the + button below to upload dental imaging or prescriptions.',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  color: const Color(0xFF7A7583),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ),

          // Floating Action Button (+ FAB, Figma node 20:21253)
          Positioned(
            right: 16,
            bottom: 24,
            child: GestureDetector(
              key: const Key('dental_records_fab'),
              onTap: _navigateToUploadDentalRecord,
              behavior: HitTestBehavior.opaque,
              child: Container(
                width: 56,
                height: 56,
                decoration: BoxDecoration(
                  color: const Color(0xFF006971),
                  shape: BoxShape.circle,
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x33006971),
                      blurRadius: 12,
                      offset: Offset(0, 6),
                    ),
                  ],
                ),
                child: const Center(
                  child: Icon(Icons.add_rounded, color: Colors.white, size: 28),
                ),
              ),
            ),
          ),

          // Fixed Frosted Top App Bar (Figma node 20:21257)
          Positioned(top: 0, left: 0, right: 0, child: _buildTopAppBar()),
        ],
      ),

      // Docked unified Bottom Navigation Bar (Tab 1: Records active)
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 1),
    );
  }

  /// Top App Bar (Figma node 20:21257)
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
                      key: const Key('dental_records_back_button'),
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
                    Flexible(
                      child: Text(
                        'Dental Records',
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

              // Right: Bell + Doctor/Profile Avatar
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CareIDNotificationButton(),
                  const SizedBox(width: 8),
                  Container(
                    width: 40,
                    height: 40,
                    padding: const EdgeInsets.all(2),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: const Color(0xFFE8DDFF),
                      border: Border.all(
                        color: const Color(0xFF28006D).withValues(alpha: 0.15),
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
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// CareID Encrypted Status Banner (Figma node 20:21113)
  Widget _buildVaultStatusBanner() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [Color(0xFF28006D), Color(0xFF3F1D8B), Color(0xFF006971)],
        ),
        borderRadius: BorderRadius.circular(20),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2628006D),
            blurRadius: 15,
            offset: Offset(0, 10),
          ),
        ],
      ),
      child: Stack(
        children: [
          // Ambient diffuse glow (Figma blur-[32px])
          Positioned(
            right: -30,
            bottom: -30,
            child: Container(
              width: 160,
              height: 160,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    Colors.white.withValues(alpha: 0.22),
                    Colors.white.withValues(alpha: 0.08),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 0.45, 1.0],
                ),
              ),
            ),
          ),
          Positioned(
            left: -30,
            top: -30,
            child: Container(
              width: 140,
              height: 140,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    const Color(0xFF006971).withValues(alpha: 0.35),
                    Colors.transparent,
                  ],
                  stops: const [0.0, 1.0],
                ),
              ),
            ),
          ),

          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header Row
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'CareID',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: Colors.white.withValues(alpha: 0.8),
                            letterSpacing: 0.6,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Encrypted CareID Status',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 22,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  SvgPicture.asset(
                    'assets/icons/record_vault_shield.svg',
                    width: 24,
                    height: 30,
                  ),
                ],
              ),

              const SizedBox(height: 20),

              // 3-Column Stats
              Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Total Records',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            color: Colors.white.withValues(alpha: 0.7),
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          _domainRecords.length.toString(),
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            context.tr('last_sync'),
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          const SizedBox(height: 4),
                          ListenableBuilder(
                            listenable: RecordsSyncTracker.instance,
                            builder: (context, _) {
                              final syncTime = RecordsSyncTracker.instance.getLastSync(
                                RecordsSyncTracker.datasetDental,
                              );
                              return Text(
                                RecordsSyncTracker.instance.formatLastSync(
                                  syncTime,
                                  isSpanish: context.isSpanish,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              );
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(
                    width: 1,
                    height: 36,
                    color: Colors.white.withValues(alpha: 0.2),
                  ),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.only(left: 16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Status',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: Colors.white.withValues(alpha: 0.7),
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: const BoxDecoration(
                                  color: Color(0xFF75F2FE),
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                'Live',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: Colors.white,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }

  /// Search and Filter Bar (Figma node 20:21142)
  Widget _buildSearchAndFilterBar() {
    return Row(
      children: [
        Expanded(
          child: Container(
            height: 52,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 2,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.search_rounded,
                  color: Color(0xFF6B7280),
                  size: 20,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    onChanged: (_) => setState(() {}),
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      color: const Color(0xFF0B1C30),
                    ),
                    decoration: InputDecoration(
                      hintText: 'Search records, doctors etc.',
                      hintStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        color: const Color(0xFF6B7280),
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 12),
        GestureDetector(
          key: const Key('dental_records_filter_button'),
          onTap: () => showRecordsFilterModal(
            context,
            current: _filterOptions,
            onApply: (opts) => setState(() => _filterOptions = opts),
          ),
          behavior: HitTestBehavior.opaque,
          child: Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: _filterOptions.isActive
                  ? const Color(0xFF28006D)
                  : const Color(0xFFDCE9FF),
              borderRadius: BorderRadius.circular(12),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 1,
                  offset: Offset(0, 1),
                ),
              ],
            ),
            child: Center(
              child: Icon(
                Icons.tune_rounded,
                color: _filterOptions.isActive
                    ? Colors.white
                    : const Color(0xFF28006D),
                size: 20,
              ),
            ),
          ),
        ),
      ],
    );
  }

  /// Category Filter Chips (Figma node 20:21152)
  Widget _buildCategoryChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: List.generate(_categories.length, (index) {
          final isSelected = _selectedCategoryIndex == index;
          return Padding(
            padding: EdgeInsets.only(
              right: index == _categories.length - 1 ? 0 : 8,
            ),
            child: GestureDetector(
              onTap: () => setState(() => _selectedCategoryIndex = index),
              child: isSelected
                  ? Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                        ),
                        borderRadius: BorderRadius.circular(9999),
                        boxShadow: const [
                          BoxShadow(
                            color: Color(0x335B14B8),
                            blurRadius: 6,
                            offset: Offset(0, 3),
                          ),
                        ],
                      ),
                      child: Center(
                        child: Text(
                          _categories[index],
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: Colors.white,
                          ),
                        ),
                      ),
                    )
                  : Container(
                      height: 44,
                      padding: const EdgeInsets.symmetric(horizontal: 20),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(9999),
                        border: Border.all(
                          color: const Color(0xFFCBC4D4),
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
                      child: Center(
                        child: Text(
                          _categories[index],
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ),
                    ),
            ),
          );
        }),
      ),
    );
  }

  /// Recent History Header (Figma node 20:21165)
  Widget _buildRecentHistoryHeader() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Flexible(
          child: Text(
            'Recent History',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
        ),
        const SizedBox(width: 8),
        GestureDetector(
          onTap: () {
            Navigator.pushNamed(context, AppRoutes.myAppointments);
          },
          child: Text(
            'View Calendar',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF006971),
            ),
          ),
        ),
      ],
    );
  }

  /// Record Article Item (Figma nodes 20:21172, 20:21212)
  Widget _buildRecordArticle({
    required String tag,
    required Color tagBgColor,
    required Color tagTextColor,
    required String date,
    required String title,
    required String clinic,
    required String doctor,
    String? statusBadgeLabel,
    required String actionLabel,
    VoidCallback? onDelete,
    bool isDeleting = false,
    required VoidCallback onTap,
  }) {
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        width: double.infinity,
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE7ECF6), width: 1),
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
          child: Stack(
            children: [
              // Watermark SVG behind the forward arrow icon (Figma node 20:21173)
              Positioned(
                right: -16,
                top: -16,
                width: 90,
                height: 96,
                child: SvgPicture.asset(
                  'assets/icons/record_watermark_dental.svg',
                  fit: BoxFit.contain,
                  colorFilter: ColorFilter.mode(
                    const Color(0xFF28006D).withValues(alpha: 0.12),
                    BlendMode.srcIn,
                  ),
                ),
              ),

              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Badges Row: Tag + Verified + Date
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: tagBgColor,
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: Text(
                                      tag,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        fontWeight: FontWeight.w700,
                                        color: tagTextColor,
                                        letterSpacing: 0.4,
                                      ),
                                    ),
                                  ),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color:
                                          (statusBadgeLabel == null ||
                                              statusBadgeLabel ==
                                                  'Clinician Verified' ||
                                              statusBadgeLabel == 'Finalized' ||
                                              statusBadgeLabel ==
                                                  'Active Prescription')
                                          ? const Color(0xFF56F5F8)
                                          : (statusBadgeLabel == 'Rejected'
                                                ? const Color(0xFFFCE8E6)
                                                : statusBadgeLabel ==
                                                      'Needs Correction'
                                                ? const Color(0xFFFFF4E5)
                                                : statusBadgeLabel == 'Approved'
                                                ? const Color(0xFFE6F4EA)
                                                : statusBadgeLabel ==
                                                      'Patient Uploaded'
                                                ? const Color(0xFFF1F5F9)
                                                : const Color(0xFFEDE7F6)),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        if (statusBadgeLabel == null ||
                                            statusBadgeLabel ==
                                                'Clinician Verified' ||
                                            statusBadgeLabel == 'Finalized' ||
                                            statusBadgeLabel ==
                                                'Active Prescription') ...[
                                          SvgPicture.asset(
                                            'assets/icons/record_verified_shield.svg',
                                            width: 11,
                                            height: 11,
                                          ),
                                          const SizedBox(width: 4),
                                        ],
                                        Text(
                                          statusBadgeLabel ??
                                              'Clinician Verified',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w600,
                                            color:
                                                (statusBadgeLabel == null ||
                                                    statusBadgeLabel ==
                                                        'Clinician Verified' ||
                                                    statusBadgeLabel ==
                                                        'Finalized' ||
                                                    statusBadgeLabel ==
                                                        'Active Prescription')
                                                ? const Color(0xFF006E70)
                                                : (statusBadgeLabel ==
                                                          'Rejected'
                                                      ? const Color(0xFFBA1A1A)
                                                      : statusBadgeLabel ==
                                                            'Needs Correction'
                                                      ? const Color(0xFFB45309)
                                                      : statusBadgeLabel ==
                                                            'Approved'
                                                      ? const Color(0xFF0F6D3F)
                                                      : statusBadgeLabel ==
                                                            'Patient Uploaded'
                                                      ? const Color(0xFF475569)
                                                      : const Color(
                                                          0xFF4F319C,
                                                        )),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              date,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF7A7583),
                              ),
                            ),
                            if (onDelete != null) ...[
                              const SizedBox(width: 6),
                              RecordCardDeleteButton(
                                onPressed: onDelete,
                                isDeleting: isDeleting,
                              ),
                            ],
                          ],
                        ),

                        const SizedBox(height: 12),

                        // Title + Clinic Row with Chevron Action
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    title,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 18,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0B1C30),
                                      letterSpacing: -0.4,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Row(
                                    children: [
                                      const Icon(
                                        Icons.location_on_outlined,
                                        size: 14,
                                        color: Color(0xFF494552),
                                      ),
                                      const SizedBox(width: 4),
                                      Expanded(
                                        child: Text(
                                          clinic,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF494552),
                                          ),
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                            Container(
                              width: 36,
                              height: 36,
                              decoration: const BoxDecoration(
                                color: Color(0xFFEFF4FF),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.chevron_right_rounded,
                                  color: Color(0xFF28006D),
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),

                  // Attending Provider & Imaging Link bottom strip
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFFEFF4FF).withValues(alpha: 0.60),
                      borderRadius: const BorderRadius.vertical(
                        bottom: Radius.circular(12),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Row(
                          children: [
                            Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: Color(0xFFE5EEFF),
                                shape: BoxShape.circle,
                              ),
                              child: const Center(
                                child: Icon(
                                  Icons.person_outline_rounded,
                                  size: 14,
                                  color: Color(0xFF28006D),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              doctor,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                          ],
                        ),
                        Row(
                          children: [
                            const Icon(
                              Icons.image_outlined,
                              size: 14,
                              color: Color(0xFF00696B),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              actionLabel,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF00696B),
                              ),
                            ),
                          ],
                        ),
                      ],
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
