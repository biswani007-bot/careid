import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import 'package:care_id_patient_app/features/records/data/health_records_service.dart';
import 'package:care_id_patient_app/features/records/presentation/models/record_detail_data.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import 'member_record_request.dart';

/// Page 47: Shared Medical Records (Figma node 20:22594)
/// Dynamic implementation linked to real family member records
class SharedMedicalRecordsPage extends StatefulWidget {
  const SharedMedicalRecordsPage({super.key});

  @override
  State<SharedMedicalRecordsPage> createState() =>
      _SharedMedicalRecordsPageState();
}

class _SharedMedicalRecordsPageState extends State<SharedMedicalRecordsPage> {
  int _selectedMemberIndex = 0;
  int _selectedFilterIndex = 0;
  final TextEditingController _searchController = TextEditingController();

  List<Map<String, String>> _members = [];
  bool _isLoadingMembers = false;
  List<RecordDetailData> _memberRecords = [];
  bool _isLoadingRecords = false;
  String? _recordsError;
  final _recordRequest = MemberRecordRequest();
  int _memberRequest = 0;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      if (mounted) setState(() {});
    });
    _loadMembers();
    AppDataSyncManager.instance.familyTick.addListener(_onFamilyTick);
  }

  void _onFamilyTick() {
    if (mounted) _loadMembers();
  }

  Future<void> _loadMembers() async {
    final request = ++_memberRequest;
    final selectedId = _members.isNotEmpty ? _members[_selectedMemberIndex]['id'] : null;
    if (mounted) setState(() => _isLoadingMembers = true);
    try {
      final res = await FamilyService.instance.getMembers();
      if (!mounted || request != _memberRequest) return;
      if (res.isSuccess && res.data != null && res.data!.isNotEmpty) {
        final List<Map<String, String>> loaded = [];
        for (final m in res.data!) {
          if ((m['id']?.toString() ?? '').isEmpty) continue;
          final fullName = m['fullName']?.toString() ?? m['name']?.toString() ?? 'Family Member';
          final rel = m['relationship']?.toString() ?? 'Member';
          final initial = fullName.trim().isNotEmpty ? fullName.trim()[0].toUpperCase() : 'F';
          final bool isDep = m['isDependent'] == true;
          loaded.add({
            'id': m['id']?.toString() ?? '',
            'name': '$fullName ($rel)',
            'rawName': fullName,
            'initial': initial,
            'avatar': isDep ? 'assets/images/patient_avatar.png' : 'assets/images/doctor_male_avatar.png',
          });
        }
        if (mounted) {
          setState(() {
            _members = loaded;
            final index = _members.indexWhere((m) => m['id'] == selectedId);
            _selectedMemberIndex = index >= 0 ? index : 0;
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
          });
          _fetchRecordsForSelectedMember();
        }
      }
    } catch (_) {
      if (mounted && request == _memberRequest) setState(() => _isLoadingMembers = false);
    }
  }

  Future<void> _fetchRecordsForSelectedMember() async {
    if (!mounted) return;
    final request = _recordRequest.begin();
    setState(() {
      _memberRecords = [];
      _recordsError = null;
      _isLoadingRecords = true;
    });

    try {
      final selectedMember = _members.isNotEmpty ? _members[_selectedMemberIndex] : null;
      final memberId = selectedMember?['id']?.toString();
      if (memberId == null || memberId.isEmpty) {
        setState(() => _isLoadingRecords = false);
        return;
      }
      final memberName = selectedMember?['rawName']?.toString() ?? 'Family Member';

      final recFuture = HealthRecordsService.instance.getRecords(
        patientName: memberName,
        familyMemberId: memberId,
      );
      final rxFuture = HealthRecordsService.instance.getPatientPrescriptions(
        'me',
        patientName: memberName,
        familyMemberId: memberId,
      );

      final results = await Future.wait([recFuture, rxFuture]);
      final recRes = results[0];
      final rxRes = results[1];

      final combined = <RecordDetailData>[
        if (recRes.isSuccess && recRes.data != null)
          ...recRes.data!.where((r) => r.familyMemberId == null || r.familyMemberId == memberId),
        if (rxRes.isSuccess && rxRes.data != null)
          ...rxRes.data!.where((r) => r.familyMemberId == null || r.familyMemberId == memberId),
      ];

      final errorMsg = (!recRes.isSuccess && !rxRes.isSuccess)
          ? (recRes.errorMessage ?? rxRes.errorMessage ?? 'Unable to load shared records')
          : null;

      if (mounted && _recordRequest.isCurrent(request) && _members.isNotEmpty && _members[_selectedMemberIndex]['id'] == memberId) {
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
    'All Records',
    'Lab Reports',
    'Prescriptions',
    'Imaging (MRI/X-Ray)',
    'Clinical Reports',
  ];

  bool _matchesCategoryFilter(RecordDetailData r) {
    final cat = r.category.trim().toLowerCase();
    final type = r.recordType.trim().toUpperCase();
    switch (_selectedFilterIndex) {
      case 0:
        return true;
      case 1:
        return cat == 'lab report' || type == 'LAB_REPORT';
      case 2:
        return cat == 'prescription' || type == 'PRESCRIPTION';
      case 3:
        return cat == 'imaging' || type == 'IMAGING_RECORD' || type == 'RADIOLOGY';
      case 4:
        return cat == 'clinical report' || type == 'CLINICAL_REPORT';
      default:
        return true;
    }
  }

  List<RecordDetailData> get _filteredMemberRecords {
    final query = _searchController.text.trim().toLowerCase();
    return _memberRecords.where((r) {
      if (!_matchesCategoryFilter(r)) return false;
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
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Section - Member Switcher
            _buildMemberSwitcher(context),

            const SizedBox(height: 24),

            // Section - Search & Filters
            _buildSearchAndFilters(),

            const SizedBox(height: 28),

            // Section - Medical History Timeline
            _buildMedicalHistoryTimeline(context),

            const SizedBox(height: 32),
          ],
        ),
      ),
      bottomNavigationBar: const CareIDBottomNavBar(currentIndex: 2),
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
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Shared Records',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 20,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF28006D),
                      letterSpacing: -0.3,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Image.asset(
                  'assets/images/card_id_badge.png',
                  height: 20,
                  fit: BoxFit.contain,
                  errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                ),
                const Spacer(),
                const CareIDNotificationButton(),
                const SizedBox(width: 8),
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
                    child: Image.asset(
                      'assets/images/patient_avatar.png',
                      fit: BoxFit.cover,
                      errorBuilder: (_, __, ___) => Container(
                        color: const Color(0xFF3F1D8B),
                        alignment: Alignment.center,
                        child: Text(
                          'A',
                          style: GoogleFonts.plusJakartaSans(
                            color: Colors.white,
                            fontWeight: FontWeight.w700,
                            fontSize: 16,
                          ),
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

  Widget _buildMemberSwitcher(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Text(
                'FAMILY MEMBERS',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  letterSpacing: 0.7,
                  color: const Color(0xFF7A7583),
                ),
              ),
            ),
            InkWell(
              onTap: () {
                Navigator.of(context).pushNamed(AppRoutes.addFamilyMemberForm);
              },
              child: Row(
                children: [
                  const Icon(Icons.person_add_alt_1_rounded, size: 16, color: Color(0xFF006971)),
                  const SizedBox(width: 4),
                  Text(
                    'Add Member',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF006971),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (_isLoadingMembers)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: 16),
            child: Center(
              child: SizedBox(
                width: 24,
                height: 24,
                child: CircularProgressIndicator(color: Color(0xFF28006D), strokeWidth: 2),
              ),
            ),
          )
        else if (_members.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFCBC4D4).withValues(alpha: 0.5)),
            ),
            child: Column(
              children: [
                const Icon(Icons.people_outline_rounded, size: 36, color: Color(0xFF7A7583)),
                const SizedBox(height: 8),
                Text(
                  'No family members connected yet',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Add family members to view and share clinical health records.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF7A7583),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton.icon(
                  onPressed: () {
                    Navigator.of(context).pushNamed(AppRoutes.addFamilyMemberForm);
                  },
                  icon: const Icon(Icons.person_add_rounded, size: 18),
                  label: const Text('Add Family Member'),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF28006D),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(9999)),
                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                  ),
                ),
              ],
            ),
          )
        else
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: Row(
              children: [
                for (int i = 0; i < _members.length; i++) ...[
                  _buildMemberAvatarItem(
                    name: _members[i]['name']!,
                    avatar: _members[i]['avatar']!,
                    initial: _members[i]['initial']!,
                    isSelected: _selectedMemberIndex == i,
                    onTap: () {
                      setState(() => _selectedMemberIndex = i);
                      _fetchRecordsForSelectedMember();
                    },
                  ),
                  const SizedBox(width: 16),
                ],
                // Add Member Button
                InkWell(
                  onTap: () {
                    Navigator.of(context).pushNamed(AppRoutes.addFamilyMemberForm);
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Column(
                    children: [
                      Container(
                        width: 64,
                        height: 64,
                        decoration: BoxDecoration(
                          color: const Color(0xFFEFF4FF),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: const Color(0xFFCBC4D4),
                            width: 2,
                            style: BorderStyle.solid,
                          ),
                        ),
                        child: const Icon(
                          Icons.add_rounded,
                          color: Color(0xFF494552),
                          size: 24,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Add',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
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
      ],
    );
  }

  Widget _buildMemberAvatarItem({
    required String name,
    required String avatar,
    required String initial,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(9999),
      child: Column(
        children: [
          Container(
            width: 64,
            height: 64,
            padding: const EdgeInsets.all(2),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(
                color: isSelected
                    ? const Color(0xFF006971)
                    : Colors.transparent,
                width: 2,
              ),
              boxShadow: isSelected
                  ? [
                      BoxShadow(
                        color: const Color(0xFF006971).withValues(alpha: 0.2),
                        blurRadius: 8,
                        spreadRadius: 2,
                      ),
                    ]
                  : null,
            ),
            child: ClipOval(
              child: Image.asset(
                avatar,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Container(
                  color: const Color(0xFF3F1D8B),
                  alignment: Alignment.center,
                  child: Text(
                    initial,
                    style: GoogleFonts.plusJakartaSans(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                      fontSize: 20,
                    ),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            name,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12,
              fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
              color: isSelected
                  ? const Color(0xFF006971)
                  : const Color(0xFF494552),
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

        const SizedBox(height: 16),

        // Horizontal Filter Chips
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              for (int i = 0; i < _filters.length; i++) ...[
                InkWell(
                  onTap: () {
                    setState(() => _selectedFilterIndex = i);
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: Container(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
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
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 15,
                        fontWeight: _selectedFilterIndex == i
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: _selectedFilterIndex == i
                            ? Colors.white
                            : const Color(0xFF494552),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
              ],
            ],
          ),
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
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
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
      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
        child: Center(
          child: Column(
            children: [
              const Icon(Icons.folder_open_outlined, size: 48, color: Color(0xFF94A3B8)),
              const SizedBox(height: 12),
              Text(
                isFilteredEmpty
                    ? 'No matching records for ${_filters[_selectedFilterIndex]}.'
                    : 'No health records found for this family member.',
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
                IconButton(
                  icon: const Icon(Icons.chevron_right, color: Color(0xFF94A3B8)),
                  onPressed: () {
                    final firstAtt = r.attachments.isNotEmpty ? r.attachments.first : null;
                    Navigator.of(context).pushNamed(
                      AppRoutes.documentViewer,
                      arguments: {
                        'title': r.title,
                        'filename': firstAtt?.filename ?? firstAtt?.name ?? r.title,
                        'attachmentId': firstAtt?.id,
                        'fileUrl': firstAtt?.fileUrl,
                        'mimeType': firstAtt?.mimeType,
                      },
                    );
                  },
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
                              child: Image.asset(
                                'assets/images/doctor_male_avatar.png',
                                fit: BoxFit.cover,
                                errorBuilder: (_, __, ___) => Container(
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
