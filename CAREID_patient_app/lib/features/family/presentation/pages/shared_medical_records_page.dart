import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import 'package:care_id_patient_app/features/records/presentation/widgets/record_delete_helper.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../widgets/family_member_avatar.dart';
import 'member_record_request.dart';

/// Page 47: Shared Medical Records (Figma node 20:22594)
/// Dynamic implementation linked to real family member records
class SharedMedicalRecordsPage extends StatefulWidget {
  final String? initialFamilyMemberId;
  final List<Map<String, String>>? testMembers;
  final Map<String, List<RecordDetailData>>? testRecordsByMemberId;

  const SharedMedicalRecordsPage({
    super.key,
    this.initialFamilyMemberId,
    this.testMembers,
    this.testRecordsByMemberId,
  });

  @override
  State<SharedMedicalRecordsPage> createState() =>
      _SharedMedicalRecordsPageState();
}

class _SharedMedicalRecordsPageState extends State<SharedMedicalRecordsPage> {
  int _selectedMemberIndex = 0;
  int _selectedFilterIndex = 0;
  String? _selectedSubcategory;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, String>> _members = [];
  bool _isLoadingMembers = false;
  List<RecordDetailData> _memberRecords = [];
  bool _isLoadingRecords = false;
  String? _recordsError;
  final _recordRequest = MemberRecordRequest();
  int _memberRequest = 0;
  bool _didInitRouteArgs = false;
  String? _routeFamilyMemberId;
  String? _routeMemberName;
  String? _routeRelationship;
  String? _routePhotoUrl;
  String? _memberValidationError;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _routeFamilyMemberId = widget.initialFamilyMemberId;
    if (widget.testMembers != null) {
      _members = List<Map<String, String>>.from(widget.testMembers!);
      _applySelectedMemberFromRoute();
      _loadTestRecordsForSelectedMember();
    } else {
      AppDataSyncManager.instance.familyTick.addListener(_onFamilyTick);
      AppDataSyncManager.instance.recordsTick.addListener(_onRecordsTick);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitRouteArgs) return;
    _didInitRouteArgs = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map) {
      final fmId = (args['familyMemberId'] ?? args['id'])?.toString().trim();
      if (fmId != null && fmId.isNotEmpty) {
        _routeFamilyMemberId = fmId;
      }
      final name = (args['memberName'] ?? args['fullName'] ?? args['name'])
          ?.toString()
          .trim();
      if (name != null && name.isNotEmpty) {
        _routeMemberName = name;
      }
      final rel = (args['relationship'] ?? args['relation'])?.toString().trim();
      if (rel != null && rel.isNotEmpty) {
        _routeRelationship = rel;
      }
      final photo = (args['photoUrl'] ?? args['avatar'])?.toString().trim();
      if (photo != null && photo.isNotEmpty) {
        _routePhotoUrl = photo;
      }
    }

    if (widget.testMembers != null) {
      _applySelectedMemberFromRoute();
      _loadTestRecordsForSelectedMember();
    } else {
      _loadMembers();
    }
  }

  void _applySelectedMemberFromRoute() {
    final targetId = _routeFamilyMemberId;
    if (targetId == null || targetId.isEmpty) {
      _memberValidationError =
          'No family member selected. Please select a family member from Family Management.';
      return;
    }
    if (_members.isNotEmpty) {
      final idx = _members.indexWhere((m) => m['id'] == targetId);
      if (idx >= 0) {
        _selectedMemberIndex = idx;
        _memberValidationError = null;
      } else {
        _memberValidationError =
            'Selected family member could not be found or accessed.';
      }
    }
  }

  void _loadTestRecordsForSelectedMember() {
    if (widget.testRecordsByMemberId == null) return;
    if (_memberValidationError != null) {
      setState(() {
        _memberRecords = [];
        _isLoadingRecords = false;
        _recordsError = _memberValidationError;
      });
      return;
    }
    final selectedMember =
        _members.isNotEmpty && _selectedMemberIndex < _members.length
            ? _members[_selectedMemberIndex]
            : null;
    final memberId = selectedMember?['id'] ?? _routeFamilyMemberId ?? '';
    if (memberId.isEmpty) {
      setState(() {
        _memberRecords = [];
        _isLoadingRecords = false;
        _recordsError = 'No family member selected.';
      });
      return;
    }
    final raw = widget.testRecordsByMemberId![memberId] ?? const [];
    setState(() {
      _memberRecords = _dedupeAndFilterMemberRecords(
        rawRecords: raw,
        memberId: memberId,
      );
      _isLoadingRecords = false;
      _recordsError = null;
    });
  }

  void _onFamilyTick() {
    if (mounted) _loadMembers();
  }

  void _onRecordsTick() {
    if (mounted) _fetchRecordsForSelectedMember();
  }

  Future<void> _loadMembers() async {
    if (widget.testMembers != null) return;
    final targetId = _routeFamilyMemberId;
    if (targetId == null || targetId.isEmpty) {
      if (mounted) {
        setState(() {
          _isLoadingMembers = false;
          _members = [];
          _memberRecords = [];
          _memberValidationError =
              'No family member selected. Please select a family member from Family Management.';
          _recordsError = _memberValidationError;
        });
      }
      return;
    }
    final request = ++_memberRequest;
    if (mounted) {
      setState(() {
        _isLoadingMembers = true;
        _memberValidationError = null;
      });
    }
    try {
      final res = await FamilyService.instance.getMembers();
      if (!mounted || request != _memberRequest) return;
      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        final List<Map<String, String>> loaded = [];
        final Set<String> seenIds = {};
        for (final m in res.data!) {
          final id = m['id']?.toString().trim() ?? '';
          final statusUpper = (m['status'] ?? '').toString().trim().toUpperCase();
          if (id.isEmpty ||
              !seenIds.add(id) ||
              m['isSelf'] == true ||
              statusUpper == 'REMOVED' ||
              statusUpper == 'DELETED' ||
              statusUpper == 'INACTIVE' ||
              statusUpper == 'REVOKED') {
            continue;
          }
          final fullName = m['fullName']?.toString() ?? m['name']?.toString() ?? 'Family Member';
          final rel = m['relationship']?.toString() ?? 'Member';
          final initial = fullName.trim().isNotEmpty ? fullName.trim()[0].toUpperCase() : 'F';
          loaded.add({
            'id': id,
            'name': '$fullName ($rel)',
            'rawName': fullName,
            'relationship': rel,
            'initial': initial,
            'avatar': (m['photoUrl'] ?? m['profilePhotoUrl'] ?? '').toString(),
          });
        }
        final index = loaded.indexWhere((m) => m['id'] == targetId);
        if (mounted) {
          if (index < 0) {
            setState(() {
              _members = [];
              _memberRecords = [];
              _isLoadingMembers = false;
              _memberValidationError =
                  'Selected family member could not be verified or accessed.';
              _recordsError = _memberValidationError;
            });
            return;
          }
          setState(() {
            _members = [loaded[index]];
            _selectedMemberIndex = 0;
            _memberValidationError = null;
            _isLoadingMembers = false;
          });
          _fetchRecordsForSelectedMember();
        }
      } else {
        if (mounted) {
          setState(() {
            _members = [];
            _memberRecords = [];
            _selectedMemberIndex = 0;
            _isLoadingMembers = false;
            _memberValidationError =
                res.errorMessage ?? 'Unable to verify selected family member.';
            _recordsError = _memberValidationError;
          });
        }
      }
    } catch (_) {
      if (mounted && request == _memberRequest) {
        setState(() {
          _isLoadingMembers = false;
          _memberValidationError = 'Unable to verify selected family member.';
          _recordsError = _memberValidationError;
        });
      }
    }
  }

  List<RecordDetailData> _dedupeAndFilterMemberRecords({
    required List<RecordDetailData> rawRecords,
    List<Map<String, dynamic>>? ocrJobs,
    String? patientName,
    required String memberId,
    bool baseRecordsLoaded = true,
  }) {
    final combined = <RecordDetailData>[];
    final seenRecordIds = <String>{};
    final seenOcrJobIds = <String>{};
    final seenAttachmentIds = <String>{};

    for (final r in rawRecords) {
      // Strictly enforce selected family member ownership: never allow null/guardian or other member IDs.
      if (r.familyMemberId != memberId) continue;
      if (r.category.trim().toUpperCase() == 'PET') continue;
      final rOcrJobId = r.ocrJobId ?? '';
      if (HealthRecordsService.instance.isRecordDeleted(r.id) ||
          HealthRecordsService.instance.isOcrJobDeleted(rOcrJobId)) {
        continue;
      }
      if (r.id.isNotEmpty && !seenRecordIds.add(r.id)) continue;
      if (rOcrJobId.isNotEmpty && !seenOcrJobIds.add(rOcrJobId)) continue;
      for (final att in r.attachments) {
        if (att.id != null && att.id!.isNotEmpty) {
          seenAttachmentIds.add(att.id!);
        }
      }
      combined.add(r);
    }

    if (ocrJobs != null) {
      for (final job in ocrJobs) {
        final jobMemberId = job['familyMemberId']?.toString().trim() ?? '';
        if (jobMemberId != memberId) continue;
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
                baseRecordsLoaded)) {
          continue;
        }
        if (attId.isNotEmpty && seenAttachmentIds.contains(attId)) {
          continue;
        }
        final mapped = RecordDetailData.fromOcrJobJson(
          job,
          patientName: patientName,
        );
        if (mapped == null) continue;
        if (mapped.category.trim().toUpperCase() == 'PET') continue;
        if (attId.isNotEmpty) seenAttachmentIds.add(attId);
        combined.add(mapped);
      }
    }

    combined.sort((a, b) {
      final da =
          a.sortTimestamp ??
          DateTime.tryParse(a.serviceDate) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      final db =
          b.sortTimestamp ??
          DateTime.tryParse(b.serviceDate) ??
          DateTime.fromMillisecondsSinceEpoch(0);
      return db.compareTo(da);
    });
    return combined;
  }

  Future<void> _fetchRecordsForSelectedMember() async {
    if (widget.testMembers != null) {
      _loadTestRecordsForSelectedMember();
      return;
    }
    if (!mounted) return;
    final request = _recordRequest.begin();
    setState(() {
      _memberRecords = [];
      _recordsError = null;
      _isLoadingRecords = true;
    });

    try {
      final selectedMember = _members.isNotEmpty ? _members[_selectedMemberIndex] : null;
      final memberId = selectedMember?['id']?.toString() ?? _routeFamilyMemberId;
      if (memberId == null || memberId.isEmpty) {
        setState(() => _isLoadingRecords = false);
        return;
      }
      final memberName = selectedMember?['rawName']?.toString() ?? _routeMemberName ?? 'Family Member';

      final recFuture = HealthRecordsService.instance.getRecords(
        patientName: memberName,
        familyMemberId: memberId,
      );
      final rxFuture = HealthRecordsService.instance.getPatientPrescriptions(
        'me',
        patientName: memberName,
        familyMemberId: memberId,
      );
      final ocrFuture = HealthRecordsService.instance.getMyOcrUploads(
        familyMemberId: memberId,
      );

      final results = await Future.wait([recFuture, rxFuture, ocrFuture]);
      final recRes = results[0] as ApiResponse<List<RecordDetailData>>;
      final rxRes = results[1] as ApiResponse<List<RecordDetailData>>;
      final ocrRes = results[2] as ApiResponse<List<Map<String, dynamic>>>;

      final rawRecords = <RecordDetailData>[
        if (recRes.isSuccess && recRes.data != null) ...recRes.data!,
        if (rxRes.isSuccess && rxRes.data != null) ...rxRes.data!,
      ];

      final combined = _dedupeAndFilterMemberRecords(
        rawRecords: rawRecords,
        ocrJobs: ocrRes.isSuccess ? ocrRes.data : null,
        patientName: memberName,
        memberId: memberId,
        baseRecordsLoaded: recRes.isSuccess,
      );

      final errorMsg = (!recRes.isSuccess && !rxRes.isSuccess)
          ? (recRes.errorMessage ?? rxRes.errorMessage ?? 'Unable to load shared records')
          : null;

      if (mounted &&
          _recordRequest.isCurrent(request) &&
          (_members.isEmpty || _members[_selectedMemberIndex]['id'] == memberId)) {
        setState(() {
          _memberRecords = combined;
          _recordsError = errorMsg;
          _isLoadingRecords = false;
        });
      }
    } catch (_) {
      if (mounted && _recordRequest.isCurrent(request)) {
        setState(() {
          _recordsError = 'Unable to load shared records. Please try again.';
          _isLoadingRecords = false;
        });
      }
    }
  }

  final List<String> _filters = [
    'Medical',
    'Vision',
    'Dental',
  ];

  static const List<String> _subcategories = [
    'Lab Report',
    'Immunization',
    'Prescription',
  ];

  bool _matchesCategoryFilter(RecordDetailData r) {
    final cat = r.category.trim().toUpperCase();
    final type = r.recordType.trim().toUpperCase();
    final isVision = cat.contains('VISION') ||
        cat.contains('OPT') ||
        cat.contains('EYE') ||
        type.contains('VISION') ||
        type.contains('OPT');
    final isDental = cat.contains('DENTAL') ||
        cat.contains('DENT') ||
        type.contains('DENTAL') ||
        type.contains('DENT');
    switch (_selectedFilterIndex) {
      case 0:
        return !isVision && !isDental && cat != 'PET';
      case 1:
        return isVision;
      case 2:
        return isDental;
      default:
        return !isVision && !isDental && cat != 'PET';
    }
  }

  bool _matchesSubcategoryFilter(RecordDetailData r) {
    final selected = _selectedSubcategory;
    if (selected == null) return true;
    switch (selected) {
      case 'Lab Report':
        return r.matchesSubcategoryFilter('Lab Reports');
      case 'Immunization':
        return r.matchesSubcategoryFilter('Immunizations');
      case 'Prescription':
        return r.matchesSubcategoryFilter('Prescriptions') ||
            r.prescribedMedications.isNotEmpty ||
            r.id.startsWith('rx-');
      default:
        return true;
    }
  }

  List<RecordDetailData> get _filteredMemberRecords {
    final query = _searchController.text.trim().toLowerCase();
    return _memberRecords.where((r) {
      if (!_matchesCategoryFilter(r)) return false;
      if (!_matchesSubcategoryFilter(r)) return false;
      if (query.isEmpty) return true;
      return r.title.toLowerCase().contains(query) ||
          r.providerName.toLowerCase().contains(query) ||
          r.providerClinic.toLowerCase().contains(query) ||
          r.primaryDiagnosis.toLowerCase().contains(query) ||
          r.category.toLowerCase().contains(query) ||
          r.recordType.toLowerCase().contains(query);
    }).toList();
  }

  void _onRequestAccess() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Colors.white,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        title: Text(
          'Request Record Access',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: const Color(0xFF28006D),
          ),
        ),
        content: Text(
          'A consent request will be sent to the primary guardian or physician to grant you access to this Cardiology Department record.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: const Color(0xFF494552),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(
              'Cancel',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w600,
                color: const Color(0xFF7A7583),
              ),
            ),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Access request sent to guardian',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  backgroundColor: const Color(0xFF28006D),
                  behavior: SnackBarBehavior.floating,
                ),
              );
              Navigator.of(context).pushNamed(AppRoutes.familyConsentRequests);
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF28006D),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(9999),
              ),
            ),
            child: Text(
              'Send Request',
              style: GoogleFonts.plusJakartaSans(
                fontWeight: FontWeight.w700,
                color: Colors.white,
              ),
            ),
          ),
        ],
      ),
    );
  }

  void _onOrderRefill() {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          'Refill order placed for Lisinopril 10mg',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
        backgroundColor: const Color(0xFF006971),
        behavior: SnackBarBehavior.floating,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
      ),
    );
  }

  @override
  void dispose() {
    AppDataSyncManager.instance.familyTick.removeListener(_onFamilyTick);
    AppDataSyncManager.instance.recordsTick.removeListener(_onRecordsTick);
    _searchController.dispose();
    super.dispose();
  }

  String get _selectedUploadCategoryCode {
    switch (_selectedFilterIndex) {
      case 1:
        return 'VISION';
      case 2:
        return 'DENTAL';
      default:
        return 'GENERAL_MEDICAL';
    }
  }

  Future<void> _openAddRecordForMember() async {
    if (_memberValidationError != null) return;
    final selectedMember =
        _members.isNotEmpty && _selectedMemberIndex < _members.length
            ? _members[_selectedMemberIndex]
            : null;
    final memberId = (selectedMember?['id'] ?? _routeFamilyMemberId ?? '').trim();
    if (memberId.isEmpty) return;
    final memberName =
        (selectedMember?['rawName'] ?? _routeMemberName ?? 'Family Member').trim();
    final relationship =
        (selectedMember?['relationship'] ?? _routeRelationship ?? '').trim();
    final avatar = (selectedMember?['avatar'] ?? _routePhotoUrl ?? '').trim();

    await Navigator.of(context).pushNamed(
      AppRoutes.uploadMedicalRecord,
      arguments: {
        'recipientType': 'FAMILY_MEMBER',
        'familyMemberId': memberId,
        'memberName': memberName,
        if (relationship.isNotEmpty) 'relationship': relationship,
        if (avatar.isNotEmpty) 'photoUrl': avatar,
        'category': _selectedUploadCategoryCode,
        if (_selectedSubcategory != null) 'subCategory': _selectedSubcategory,
        'lockOwner': true,
        'returnToFamilySharedRecords': true,
      },
    );
    if (mounted) {
      _fetchRecordsForSelectedMember();
    }
  }

  @override
  Widget build(BuildContext context) {
    final canAddRecord = _memberValidationError == null &&
        ((_members.isNotEmpty && _selectedMemberIndex < _members.length) ||
            (_routeFamilyMemberId != null && _routeFamilyMemberId!.isNotEmpty));

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 92),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section - Member Switcher
            _buildMemberSwitcher(context),

            const SizedBox(height: 16),

            // Section - Search & Filters
            _buildSearchAndFilters(),

            const SizedBox(height: 20),

            // Section - Medical History Timeline
            _buildMedicalHistoryTimeline(context),

            const SizedBox(height: 24),
          ],
        ),
      ),
      floatingActionButton: canAddRecord
          ? Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  key: const Key('shared_records_add_record_button'),
                  onTap: _openAddRecordForMember,
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    height: 44,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      gradient: const LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          Color(0xFFA44CFF),
                          Color(0xFF5B14B8),
                        ],
                      ),
                      borderRadius: BorderRadius.circular(9999),
                      boxShadow: [
                        BoxShadow(
                          color: const Color(0xFF5B14B8).withValues(alpha: 0.28),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.add_rounded,
                          color: Colors.white,
                          size: 18,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Add Record',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            )
          : null,
      floatingActionButtonLocation: FloatingActionButtonLocation.endFloat,
      bottomNavigationBar: CareIDBottomNavBar(
        currentIndex: (ModalRoute.of(context)?.settings.arguments is Map &&
                (ModalRoute.of(context)?.settings.arguments as Map)['originTabIndex'] is int)
            ? (ModalRoute.of(context)?.settings.arguments as Map)['originTabIndex'] as int
            : 1,
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: BoxDecoration(
          color: const Color(0xFFF8F9FF).withValues(alpha: 0.8),
          border: Border(
            bottom: BorderSide(
              color: Colors.black.withValues(alpha: 0.05),
              width: 1,
            ),
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                InkWell(
                  onTap: () {
                    if (Navigator.of(context).canPop()) {
                      Navigator.of(context).pop();
                    } else {
                      Navigator.of(context).pushReplacementNamed(
                        AppRoutes.familyDashboard,
                      );
                    }
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: const Padding(
                    padding: EdgeInsets.all(8),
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
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            'Shared Records',
                            maxLines: 1,
                            softWrap: false,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF28006D),
                              letterSpacing: -0.3,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 6),
                      Image.asset(
                        'assets/images/card_id_badge.png',
                        height: 16,
                        fit: BoxFit.contain,
                        errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const CareIDNotificationButton(),
                const SizedBox(width: 6),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFE8DDFF),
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
          ),
        ),
      ),
    );
  }

  Widget _buildMemberSwitcher(BuildContext context) {
    if (_isLoadingMembers && (_routeMemberName == null || _routeMemberName!.isEmpty)) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 16),
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(color: Color(0xFF28006D), strokeWidth: 2),
          ),
        ),
      );
    }

    if (_memberValidationError != null) {
      return Container(
        key: const Key('selected_member_error_card'),
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFFDAD6)),
        ),
        child: Row(
          children: [
            const Icon(Icons.error_outline_rounded, color: Color(0xFFBA1A1A), size: 28),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                _memberValidationError!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                ),
              ),
            ),
          ],
        ),
      );
    }

    final selectedMember =
        _members.isNotEmpty && _selectedMemberIndex < _members.length
            ? _members[_selectedMemberIndex]
            : null;
    final memberId = selectedMember?['id'] ?? _routeFamilyMemberId ?? '';
    final fullName = (selectedMember?['rawName'] ?? _routeMemberName ?? '').trim();
    final relationship =
        (selectedMember?['relationship'] ?? _routeRelationship ?? '').trim();
    final avatar = (selectedMember?['avatar'] ?? _routePhotoUrl ?? '').trim();

    return Container(
      key: const Key('selected_member_identity_card'),
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.6)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withValues(alpha: 0.06),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 56,
            height: 56,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: const Color(0xFF006971), width: 2),
            ),
            child: FamilyMemberAvatar(
              memberId: memberId.isEmpty ? null : memberId,
              photoUrl: avatar.isEmpty ? null : avatar,
              size: 52,
              borderRadius: 26,
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  fullName.isNotEmpty ? fullName : 'Family Member',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                if (relationship.isNotEmpty) ...[
                  const SizedBox(height: 2),
                  Text(
                    relationship,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF006971),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilters() {
    return Column(
      children: [
        // Search Input
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0xFFCBC4D4)),
          ),
          child: TextField(
            controller: _searchController,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w500,
              color: const Color(0xFF0B1C30),
            ),
            decoration: InputDecoration(
              hintText: 'Search medical records, doctors, clinics...',
              hintStyle: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: const Color(0xFF6B7280),
              ),
              prefixIcon: const Icon(
                Icons.search_rounded,
                color: Color(0xFF6B7280),
                size: 22,
              ),
              border: InputBorder.none,
              contentPadding: const EdgeInsets.symmetric(
                vertical: 16,
                horizontal: 16,
              ),
            ),
          ),
        ),

        const SizedBox(height: 12),

        // Main Category Tabs (Medical | Vision | Dental) - 3 equal-width tabs
        Row(
          children: [
            for (int i = 0; i < _filters.length; i++) ...[
              Expanded(
                child: InkWell(
                  onTap: () {
                    setState(() {
                      if (_selectedFilterIndex != i) {
                        _selectedFilterIndex = i;
                        _selectedSubcategory = null;
                      }
                    });
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    height: 40,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9999),
                      gradient: _selectedFilterIndex == i
                          ? const LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: [
                                Color(0xFFA44CFF),
                                Color(0xFF5B14B8),
                              ],
                            )
                          : null,
                      color: _selectedFilterIndex == i
                          ? null
                          : const Color(0xFFE5EEFF),
                    ),
                    child: Text(
                      _filters[i],
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14.5,
                        fontWeight: _selectedFilterIndex == i
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: _selectedFilterIndex == i
                            ? Colors.white
                            : const Color(0xFF494552),
                      ),
                    ),
                  ),
                ),
              ),
              if (i < _filters.length - 1) const SizedBox(width: 8),
            ],
          ],
        ),

        const SizedBox(height: 10),

        // Subcategory Filter Chips (Lab Report | Immunization | Prescription) - single aligned row
        Row(
          children: [
            for (int i = 0; i < _subcategories.length; i++) ...[
              Expanded(
                child: InkWell(
                  onTap: () {
                    final sub = _subcategories[i];
                    setState(() {
                      _selectedSubcategory =
                          _selectedSubcategory == sub ? null : sub;
                    });
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(9999),
                      color: _selectedSubcategory == _subcategories[i]
                          ? const Color(0xFF28006D)
                          : Colors.white,
                      border: Border.all(
                        color: _selectedSubcategory == _subcategories[i]
                            ? const Color(0xFF28006D)
                            : const Color(0xFFCBC4D4),
                      ),
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        _subcategories[i],
                        maxLines: 1,
                        softWrap: false,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12.5,
                          fontWeight: _selectedSubcategory == _subcategories[i]
                              ? FontWeight.w600
                              : FontWeight.w500,
                          color: _selectedSubcategory == _subcategories[i]
                              ? Colors.white
                              : const Color(0xFF494552),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              if (i < _subcategories.length - 1) const SizedBox(width: 8),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildMedicalHistoryTimeline(BuildContext context) {
    if (_isLoadingRecords) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 40),
        child: Center(child: CircularProgressIndicator(color: Color(0xFF006971))),
      );
    }

    if (_recordsError != null) {
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.error_outline_rounded, size: 48, color: Color(0xFFBA1A1A)),
              const SizedBox(height: 12),
              Text(
                _recordsError!,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 12),
              ElevatedButton(
                onPressed: _fetchRecordsForSelectedMember,
                style: ElevatedButton.styleFrom(
                  backgroundColor: const Color(0xFF28006D),
                  foregroundColor: Colors.white,
                ),
                child: const Text('Retry'),
              ),
            ],
          ),
        ),
      );
    }

    final filtered = _filteredMemberRecords;

    if (filtered.isEmpty) {
      final isFilteredEmpty = _memberRecords.isNotEmpty;
      final categoryLabel = _filters[_selectedFilterIndex];
      final emptyTitle = _selectedSubcategory != null
          ? 'No ${_selectedSubcategory!.toLowerCase()} records found in $categoryLabel for this family member.'
          : (isFilteredEmpty
              ? 'No matching ${categoryLabel.toLowerCase()} records for this family member.'
              : 'No ${categoryLabel.toLowerCase()} records found for this family member.');
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.folder_open_outlined, size: 48, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF64748B),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                isFilteredEmpty
                    ? 'Try selecting another category or clearing your search.'
                    : 'Scanned prescriptions and medical files will appear here.',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: const Color(0xFF94A3B8),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: [
        for (final r in filtered) ...[
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFE2E8F0)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withOpacity(0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.description_outlined, color: Color(0xFF0284C7)),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        r.title,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0F172A),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${r.providerName.isNotEmpty ? r.providerName : "Clinician"} • ${r.providerClinic.isNotEmpty ? r.providerClinic : "CareID Health"}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: const Color(0xFF64748B),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        r.serviceDate.isNotEmpty ? r.serviceDate : "Recent",
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF94A3B8),
                        ),
                      ),
                    ],
                  ),
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    RecordCardDeleteButton(
                      key: Key('shared_record_delete_${r.id}'),
                      onPressed: () async {
                        final tabLabel = _selectedFilterIndex == 1
                            ? 'Vision'
                            : (_selectedFilterIndex == 2 ? 'Dental' : 'Medical');
                        final deleted = await confirmAndDeleteRecord(
                          context: context,
                          title: 'Delete $tabLabel Record?',
                          message:
                              'Are you sure you want to delete this record? This action may affect access to the record and its attached document.',
                          confirmLabel: 'Delete Record',
                          onConfirmDelete: () =>
                              HealthRecordsService.instance.deleteRecordOrOcrJob(r),
                        );
                        if (deleted && mounted) {
                          setState(() {
                            _memberRecords.removeWhere((item) => item.id == r.id);
                          });
                          AppDataSyncManager.instance.notifyRecordsUpdated();
                          await _fetchRecordsForSelectedMember();
                        }
                      },
                    ),
                    IconButton(
                      key: Key('shared_record_open_${r.id}'),
                      icon: const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                      onPressed: () async {
                        if (r.isOcrPendingItem &&
                            r.id.isEmpty &&
                            r.attachments.isNotEmpty) {
                          final firstAtt = r.attachments.first;
                          await Navigator.of(context).pushNamed(
                            AppRoutes.documentViewer,
                            arguments: {
                              'title': r.title,
                              'filename': firstAtt.filename ?? firstAtt.name ?? r.title,
                              'attachmentId': firstAtt.id,
                              'fileUrl': firstAtt.fileUrl,
                              'mimeType': firstAtt.mimeType,
                            },
                          );
                        } else {
                          await Navigator.of(context).pushNamed(
                            AppRoutes.recordDetail,
                            arguments: r,
                          );
                        }
                        if (mounted) {
                          await _fetchRecordsForSelectedMember();
                        }
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildTimelineItem1(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline Dot
        Container(
          width: 16,
          height: 16,
          margin: const EdgeInsets.only(top: 20),
          decoration: BoxDecoration(
            color: const Color(0xFF006971),
            shape: BoxShape.circle,
            boxShadow: [
              BoxShadow(
                color: const Color(0xFF006971).withValues(alpha: 0.25),
                spreadRadius: 4,
              ),
            ],
          ),
        ),

        const SizedBox(width: 16),

        // Main Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(21),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBC4D4)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFF75F2FE).withValues(alpha: 0.3),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.science_outlined,
                        color: Color(0xFF006971),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Annual Blood Panel',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'City General Hospital',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF7A7583),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Oct 24, 2023',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF28006D),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF006971).withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.check_circle_rounded,
                                size: 13,
                                color: Color(0xFF006971),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Verified',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF006971),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Horizontal Divider
                Divider(
                  color: const Color(0xFFCBC4D4).withValues(alpha: 0.4),
                  height: 1,
                ),

                const SizedBox(height: 14),

                // Bottom Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    // Doctors Avatar Badges
                    Row(
                      children: [
                        Container(
                          width: 32,
                          height: 32,
                          decoration: BoxDecoration(
                            color: const Color(0xFF3F1D8B),
                            shape: BoxShape.circle,
                            border: Border.all(color: Colors.white, width: 2),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            'HV',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFFAB8EFD),
                            ),
                          ),
                        ),
                        Transform.translate(
                          offset: const Offset(-8, 0),
                          child: Container(
                            width: 32,
                            height: 32,
                            decoration: BoxDecoration(
                              shape: BoxShape.circle,
                              border: Border.all(color: Colors.white, width: 2),
                            ),
                            child: ClipOval(
                              child: Container(
                                color: const Color(0xFF006971),
                                alignment: Alignment.center,
                                child: const Icon(
                                  Icons.person,
                                  size: 16,
                                  color: Colors.white,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),

                    // View Details Button
                    InkWell(
                      onTap: () {
                        Navigator.of(context).pushNamed(
                          AppRoutes.documentViewer,
                          arguments: {
                            'title': 'Annual Blood Panel',
                            'date': 'Oct 24, 2023',
                            'provider': 'City General Hospital',
                          },
                        );
                      },
                      child: Row(
                        children: [
                          Text(
                            'View Details',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF006971),
                            ),
                          ),
                          const SizedBox(width: 4),
                          const Icon(
                            Icons.arrow_forward_ios_rounded,
                            size: 13,
                            color: Color(0xFF006971),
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
      ],
    );
  }

  Widget _buildTimelineItem2(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline Dot (Gray for restricted)
        Container(
          width: 16,
          height: 16,
          margin: const EdgeInsets.only(top: 20),
          decoration: const BoxDecoration(
            color: Color(0xFFCBC4D4),
            shape: BoxShape.circle,
          ),
        ),

        const SizedBox(width: 16),

        // Restricted Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(21),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF).withValues(alpha: 0.5),
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: const Color(0xFFCBC4D4),
                style: BorderStyle.solid,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFFBA1A1A).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.lock_outline_rounded,
                        color: Color(0xFFBA1A1A),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Opacity(
                            opacity: 0.6,
                            child: Text(
                              'Sensitive Record',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 18,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF0B1C30),
                              ),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Cardiology Department',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF7A7583),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          'Sep 12, 2023',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF7A7583),
                          ),
                        ),
                        const SizedBox(height: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFFBA1A1A).withValues(
                              alpha: 0.1,
                            ),
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.lock_rounded,
                                size: 12,
                                color: Color(0xFFBA1A1A),
                              ),
                              const SizedBox(width: 4),
                              Text(
                                'Sensitive',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFFBA1A1A),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ],
                ),

                const SizedBox(height: 16),

                // Auth Required Banner
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: const Color(0xFFD3E4FE).withValues(alpha: 0.4),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(
                            Icons.lock_clock_rounded,
                            color: Color(0xFF494552),
                            size: 18,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Auth required to\nview this content',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF494552),
                              height: 1.2,
                            ),
                          ),
                        ],
                      ),
                      ElevatedButton(
                        onPressed: _onRequestAccess,
                        style: ElevatedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 10,
                          ),
                          backgroundColor: const Color(0xFF5B14B8),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                        child: Text(
                          'Request\nAccess',
                          textAlign: TextAlign.center,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                            height: 1.1,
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
    );
  }

  Widget _buildTimelineItem3(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Timeline Dot
        Container(
          width: 16,
          height: 16,
          margin: const EdgeInsets.only(top: 20),
          decoration: const BoxDecoration(
            color: Color(0xFF006971),
            shape: BoxShape.circle,
          ),
        ),

        const SizedBox(width: 16),

        // Main Card
        Expanded(
          child: Container(
            padding: const EdgeInsets.all(21),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBC4D4)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.04),
                  blurRadius: 4,
                  offset: const Offset(0, 1),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Row
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: const Color(0xFF3F1D8B).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(
                        Icons.medication_liquid_rounded,
                        color: Color(0xFF3F1D8B),
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Chronic Care Prescription',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'Dr. Elena Rodriguez',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF7A7583),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Text(
                      'Aug 05, 2023',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                // Medication Detail Box
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFE5EEFF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 6,
                        height: 38,
                        decoration: BoxDecoration(
                          color: const Color(0xFF006971),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Lisinopril 10mg',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                              letterSpacing: 0.3,
                            ),
                          ),
                          Text(
                            'Once daily with water',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: const Color(0xFF494552),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Horizontal Divider
                Divider(
                  color: const Color(0xFFCBC4D4).withValues(alpha: 0.4),
                  height: 1,
                ),

                const SizedBox(height: 14),

                // Bottom Row
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      '2 Refills remaining',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        fontStyle: FontStyle.italic,
                        color: const Color(0xFF7A7583),
                      ),
                    ),
                    InkWell(
                      onTap: _onOrderRefill,
                      child: Row(
                        children: [
                          Text(
                            'Order Refill',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 15,
                              fontWeight: FontWeight.w500,
                              color: const Color(0xFF006971),
                            ),
                          ),
                          const SizedBox(width: 6),
                          const Icon(
                            Icons.sync_rounded,
                            size: 18,
                            color: Color(0xFF006971),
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
      ],
    );
  }
}
