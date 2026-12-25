import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../../core/widgets/care_id_notification_button.dart';
import 'package:care_id_patient_app/features/family/data/family_service.dart';
import 'package:care_id_patient_app/features/profile/data/demo_patient_profile_store.dart';
import '../../../../core/state/app_data_sync_manager.dart';
import '../widgets/family_member_avatar.dart';

/// Page 39: Family Member List (Figma node 20:21825)
/// Exact implementation matching Figma node 20:21825
class FamilyMemberListPage extends StatefulWidget {
  final List<Map<String, dynamic>>? testMembers;
  final String? testLoadError;

  const FamilyMemberListPage({
    super.key,
    this.testMembers,
    this.testLoadError,
  });

  @override
  State<FamilyMemberListPage> createState() => _FamilyMemberListPageState();
}

class _FamilyMemberListPageState extends State<FamilyMemberListPage> {
  int _selectedFilter = 0; // 0: All, 1: Parents, 2: Children, 3: Spouse, 4: Siblings
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  final List<String> _filters = ['All', 'Parents', 'Children', 'Spouse', 'Siblings'];

  final List<Map<String, dynamic>> _members = [];
  bool _isLoading = false;
  String? _loadError;
  int? _totalActiveMembersCount;

  int _originTabIndex(BuildContext context) {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args is Map && args['originTabIndex'] is int) {
      final idx = args['originTabIndex'] as int;
      if (idx >= 0 && idx <= 3) return idx;
    }
    return 1;
  }

  @override
  void initState() {
    super.initState();
    if (widget.testMembers != null || widget.testLoadError != null) {
      _loadError = widget.testLoadError;
      if (widget.testMembers != null) {
        final normalized = _normalizeActiveMembers(widget.testMembers!);
        _members.addAll(normalized);
        _totalActiveMembersCount = normalized.length;
      }
    } else {
      _syncFamilyMembers();
      AppDataSyncManager.instance.familyTick.addListener(_onFamilyTick);
    }
  }

  void _onFamilyTick() {
    if (mounted) {
      _syncFamilyMembers();
    }
  }

  @override
  void dispose() {
    AppDataSyncManager.instance.familyTick.removeListener(_onFamilyTick);
    _searchController.dispose();
    super.dispose();
  }

  List<Map<String, dynamic>> _normalizeActiveMembers(
    List<Map<String, dynamic>> rawMembers,
  ) {
    final List<Map<String, dynamic>> loaded = [];
    final Set<String> seenIds = {};
    for (final member in rawMembers) {
      final id = (member['id'] ?? member['familyMemberId'])?.toString().trim() ?? '';
      final statusUpper = (member['status'] ?? '').toString().trim().toUpperCase();
      final relUpper = (member['relationship'] ?? member['relation'] ?? '')
          .toString()
          .trim()
          .toUpperCase();
      if (member['isSelf'] == true ||
          relUpper == 'SELF' ||
          statusUpper == 'REMOVED' ||
          statusUpper == 'DELETED' ||
          statusUpper == 'INACTIVE' ||
          statusUpper == 'REVOKED' ||
          member['isDeleted'] == true) {
        continue;
      }
      if (id.isNotEmpty && !seenIds.add(id)) {
        continue;
      }
      final name = member['fullName']?.toString() ?? member['name']?.toString() ?? 'Family Member';
      final relation = member['relationship']?.toString() ?? member['relation']?.toString() ?? 'Relative';
      final relLower = relation.toLowerCase();
      String category = 'Spouse';
      if (relLower.contains('father') || relLower.contains('mother') || relLower.contains('parent')) {
        category = 'Parents';
      } else if (relLower.contains('son') || relLower.contains('daughter') || relLower.contains('child')) {
        category = 'Children';
      } else if (relLower.contains('sibling') || relLower.contains('brother') || relLower.contains('sister')) {
        category = 'Siblings';
      }

      final bool isGuardian = member['isGuardian'] == true;
      final bool isDependent = member['isDependent'] == true;
      final String consent = isGuardian ? 'Full Access' : (isDependent ? 'Parental Proxy' : 'View Only');
      final String verificationStatus =
          member['verificationStatus']?.toString().trim() ?? '';
      final String statusDisplay = verificationStatus.isNotEmpty
          ? verificationStatus
          : (statusUpper == 'ACTIVE' ? 'Active Profile' : 'Pending');
      final String careIdNumber =
          (member['careIdNumber'] ??
                  member['careId'] ??
                  member['patientNumber'] ??
                  '')
              .toString()
              .trim();

      loaded.add({
        'id': id.isNotEmpty ? id : member['id']?.toString(),
        'familyMemberId': id.isNotEmpty ? id : member['id']?.toString(),
        'fullName': name,
        'name': name,
        'relationship': relation,
        'relation': relation,
        'relationshipType': member['relationshipType']?.toString(),
        'careIdNumber': careIdNumber,
        'isDependent': isDependent,
        'isGuardian': isGuardian,
        'status': member['status']?.toString(),
        'verificationStatus': verificationStatus,
        'notes': member['notes']?.toString(),
        'phone': member['phone']?.toString(),
        'photoUrl': member['photoUrl']?.toString(),
        'category': category,
        'verified': statusUpper == 'ACTIVE',
        'healthCardStatus': statusUpper == 'ACTIVE' ? 'Active' : 'Pending',
        'healthCardColor': statusUpper == 'ACTIVE' ? const Color(0xFF006971) : const Color(0xFF7A7583),
        'insurance': statusDisplay,
        'consentStatus': consent,
        'consentColor': const Color(0xFF006971),
        'avatar': (member['photoUrl'] ?? member['profilePhotoUrl'] ?? '').toString(),
        'isPending': statusUpper != 'ACTIVE' && statusUpper.isNotEmpty,
      });
    }
    return loaded;
  }

  Future<void> _syncFamilyMembers() async {
    if (widget.testMembers != null || widget.testLoadError != null) return;
    if (mounted) {
      setState(() {
        if (_members.isEmpty) _isLoading = true;
        _loadError = null;
      });
    }
    try {
      final res = await FamilyService.instance.getMembers();
      if (!res.isSuccess || res.data == null) {
        if (mounted) {
          setState(() {
            _isLoading = false;
            _totalActiveMembersCount = null;
            _loadError = res.errorMessage ?? 'Unable to load family members.';
          });
        }
        return;
      }

      final activeLoaded = _normalizeActiveMembers(res.data!);
      final int activeCount = activeLoaded.length;
      final List<Map<String, dynamic>> loaded = List.from(activeLoaded);

      // Also load pending invitations (excluded from active member count)
      final invRes = await FamilyService.instance.getInvitations();
      if (invRes.isSuccess && invRes.data != null) {
        for (final inv in invRes.data!) {
          if (inv['status']?.toString().toUpperCase() == 'PENDING') {
            final name = inv['inviteeName']?.toString() ?? inv['inviteePhone']?.toString() ?? 'Invited Member';
            final relation = inv['relationship']?.toString() ?? 'Family';
            final relLower = relation.toLowerCase();
            String category = 'Spouse';
            if (relLower.contains('parent') || relLower.contains('father') || relLower.contains('mother')) {
              category = 'Parents';
            } else if (relLower.contains('child') || relLower.contains('son') || relLower.contains('daughter')) {
              category = 'Children';
            } else if (relLower.contains('sibling')) {
              category = 'Siblings';
            }

            loaded.add({
              'invitationId': inv['id']?.toString(),
              'phone': inv['inviteePhone']?.toString(),
              'name': name,
              'relation': '$relation • Invited',
              'careIdNumber': '',
              'category': category,
              'verified': false,
              'healthCardStatus': 'Pending Invite',
              'healthCardColor': const Color(0xFF7A7583),
              'insurance': 'Awaiting Acceptance',
              'consentStatus': 'Invite Sent',
              'consentColor': const Color(0xFFBA1A1A),
              'avatar': '',
              'isPending': true,
            });
          }
        }
      }

      if (mounted) {
        setState(() {
          _isLoading = false;
          _loadError = null;
          _totalActiveMembersCount = activeCount;
          _members.clear();
          _members.addAll(loaded);
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _isLoading = false;
          _totalActiveMembersCount = null;
          _loadError = 'Unable to load family members.';
        });
      }
    }
  }


  List<Map<String, dynamic>> get _filteredMembers {
    return _members.where((m) {
      if (_selectedFilter != 0 && m['category'] != _filters[_selectedFilter]) {
        return false;
      }
      if (_searchQuery.isNotEmpty) {
        final q = _searchQuery.toLowerCase();
        final name = (m['name'] as String).toLowerCase();
        final rel = (m['relation'] as String).toLowerCase();
        return name.contains(q) || rel.contains(q);
      }
      return true;
    }).toList();
  }

  Future<void> _openAddFamilyMember() async {
    final origin = _originTabIndex(context);
    await Navigator.of(context).pushNamed(
      AppRoutes.addFamilyMemberForm,
      arguments: {'originTabIndex': origin},
    );
    if (mounted) {
      await _syncFamilyMembers();
    }
  }

  Future<void> _openMemberProfile(Map<String, dynamic> member) async {
    final origin = _originTabIndex(context);
    if (member['isPending'] == true && member['invitationId'] != null) {
      await Navigator.of(context).pushNamed(
        AppRoutes.invitationSent,
        arguments: {...member, 'originTabIndex': origin},
      );
    } else {
      await Navigator.of(context).pushNamed(
        AppRoutes.sharedHealthCardDependent,
        arguments: {
          'id': member['id'],
          'familyMemberId': member['familyMemberId'] ?? member['id'],
          'fullName': member['fullName'] ?? member['name'],
          'name': member['name'],
          'relationship': member['relationship'] ?? member['relation'],
          'relation': member['relation'],
          'relationshipType': member['relationshipType'],
          'careIdNumber': member['careIdNumber'],
          'isDependent': member['isDependent'],
          'status': member['status'],
          'verificationStatus': member['verificationStatus'],
          'notes': member['notes'],
          'phone': member['phone'],
          'photoUrl': member['photoUrl'],
          'avatar': member['avatar'],
          'originTabIndex': origin,
        },
      );
    }
    if (mounted) {
      await _syncFamilyMembers();
    }
  }

  @override
  Widget build(BuildContext context) {
    final list = _filteredMembers;
    final originTabIndex = _originTabIndex(context);

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      appBar: _buildTopAppBar(context),
      body: SingleChildScrollView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Search Bar
            _buildSearchBar(),

            const SizedBox(height: 16),

            // Horizontal Filter Chips
            _buildHorizontalFilterChips(),

            const SizedBox(height: 20),

            // Summary Count & + Add Family Member Action
            SizedBox(
              width: double.infinity,
              child: Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 12,
                runSpacing: 10,
                children: [
                  if (_loadError == null && _totalActiveMembersCount != null)
                    Text(
                      'Total Family Members: $_totalActiveMembersCount',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF28006D),
                      ),
                    )
                  else if (_isLoading)
                    Text(
                      'Loading family members...',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF494552),
                      ),
                    ),
                  ElevatedButton.icon(
                    key: const Key('add_family_member_button'),
                    onPressed: _openAddFamilyMember,
                    icon: const Icon(Icons.add_rounded, size: 18, color: Colors.white),
                    label: Text(
                      'Add Family Member',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: const Color(0xFF006971),
                      foregroundColor: Colors.white,
                      elevation: 0,
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Member Cards / Loading / Error / Empty State
            if (_isLoading && list.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(
                  child: CircularProgressIndicator(color: Color(0xFF28006D)),
                ),
              )
            else if (_loadError != null && list.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(24),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: const Color(0xFFFFDAD6)),
                ),
                child: Column(
                  children: [
                    const Icon(Icons.error_outline_rounded, size: 36, color: Color(0xFFBA1A1A)),
                    const SizedBox(height: 10),
                    Text(
                      _loadError!,
                      textAlign: TextAlign.center,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton(
                      onPressed: _syncFamilyMembers,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                      ),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              )
            else if (list.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 40),
                child: Center(
                  child: Column(
                    children: [
                      const Icon(Icons.people_outline_rounded, size: 40, color: Color(0xFF7A7583)),
                      const SizedBox(height: 12),
                      Text(
                        'No family members found',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Tap + Add Family Member to register or link dependents.',
                        textAlign: TextAlign.center,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13,
                          color: const Color(0xFF7A7583),
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else
              ListView.separated(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: list.length,
                separatorBuilder: (_, __) => const SizedBox(height: 16),
                itemBuilder: (context, index) {
                  return _buildMemberCard(context, list[index]);
                },
              ),

            const SizedBox(height: 80),
          ],
        ),
      ),
      bottomNavigationBar: CareIDBottomNavBar(currentIndex: originTabIndex),
      floatingActionButton: FloatingActionButton(
        backgroundColor: const Color(0xFF006971),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        elevation: 4,
        onPressed: _openAddFamilyMember,
        child: const Icon(Icons.person_add_alt_1_rounded, color: Colors.white, size: 24),
      ),
    );
  }

  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    final screenWidth = MediaQuery.of(context).size.width;
    final isCompact = screenWidth < 380;
    final titleFontSize = isCompact ? 16.0 : (screenWidth < 405 ? 17.0 : 18.0);
    final showInlineBadge = screenWidth >= 390;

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
            padding: EdgeInsets.symmetric(horizontal: isCompact ? 12 : 16),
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
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Flexible(
                        child: Text(
                          'Family Management',
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: titleFontSize,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF28006D),
                            letterSpacing: -0.3,
                          ),
                        ),
                      ),
                      if (showInlineBadge) ...[
                        const SizedBox(width: 6),
                        Image.asset(
                          'assets/images/card_id_badge.png',
                          height: 16,
                          fit: BoxFit.contain,
                          errorBuilder: (_, __, ___) => const SizedBox(),
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(width: 4),
                const CareIDNotificationButton(),
                const SizedBox(width: 6),
                GestureDetector(
                  onTap: () => Navigator.of(context).pushNamed(AppRoutes.smartHealthCard),
                  child: Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: const Color(0xFF3F1D8B), width: 2),
                    ),
                    child: ClipOval(
                      child: ListenableBuilder(
                        listenable: DemoPatientProfileStore.instance,
                        builder: (context, _) => CareIDAvatarImage(
                          avatarUrl: DemoPatientProfileStore
                              .instance
                              .currentProfile
                              .avatarAsset,
                          width: 32,
                          height: 32,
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

  Widget _buildSearchBar() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            blurRadius: 2,
            offset: const Offset(0, 1),
          ),
        ],
      ),
      child: TextField(
        controller: _searchController,
        onChanged: (val) => setState(() => _searchQuery = val.trim()),
        style: GoogleFonts.plusJakartaSans(fontSize: 15, color: const Color(0xFF0B1C30)),
        decoration: InputDecoration(
          hintText: 'Search family members...',
          hintStyle: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            color: const Color(0xFF6B7280),
          ),
          prefixIcon: const Icon(Icons.search, color: Color(0xFF6B7280), size: 20),
          border: InputBorder.none,
          contentPadding: const EdgeInsets.symmetric(vertical: 16),
        ),
      ),
    );
  }

  Widget _buildHorizontalFilterChips() {
    return SizedBox(
      height: 44,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        itemCount: _filters.length,
        separatorBuilder: (_, __) => const SizedBox(width: 10),
        itemBuilder: (context, index) {
          final isSelected = _selectedFilter == index;
          if (isSelected) {
            return Container(
              height: 44,
              padding: const EdgeInsets.symmetric(horizontal: 22),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                ),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: Center(
                child: Text(
                  _filters[index],
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 15,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            );
          } else {
            return InkWell(
              borderRadius: BorderRadius.circular(9999),
              onTap: () => setState(() => _selectedFilter = index),
              child: Container(
                height: 44,
                padding: const EdgeInsets.symmetric(horizontal: 22),
                decoration: BoxDecoration(
                  color: const Color(0xFFDCE9FF),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Center(
                  child: Text(
                    _filters[index],
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
              ),
            );
          }
        },
      ),
    );
  }

  Widget _buildMemberCard(BuildContext context, Map<String, dynamic> member) {
    final bool isPending = member['isPending'] == true;
    final String name = member['name'] as String;

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF28006D).withValues(alpha: 0.08),
            blurRadius: 15,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header: Avatar, Name & Verified Badge
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: FamilyMemberAvatar(
                  memberId: member['id']?.toString(),
                  photoUrl: member['photoUrl']?.toString(),
                  size: 64,
                  borderRadius: 16,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 17,
                              fontWeight: FontWeight.w700,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (member['verified'] == true)
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFF75F2FE).withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.verified, size: 12, color: Color(0xFF006971)),
                                const SizedBox(width: 4),
                                Text(
                                  'Verified',
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF006971),
                                  ),
                                ),
                              ],
                            ),
                          )
                        else
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                            decoration: BoxDecoration(
                              color: const Color(0xFFCBC4D4).withValues(alpha: 0.3),
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Text(
                              'Pending',
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF7A7583),
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      member['relation'] as String,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: const Color(0xFF494552),
                      ),
                    ),
                    if ((member['careIdNumber'] ?? '').toString().trim().isNotEmpty) ...[
                      const SizedBox(height: 2),
                      Text(
                        'CareID: ${member['careIdNumber']}',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
          ),

          const SizedBox(height: 16),

          // Status Bento Items
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Health Card Status',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Container(
                        width: 8,
                        height: 8,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: member['healthCardColor'] as Color,
                        ),
                      ),
                      const SizedBox(width: 6),
                      Flexible(
                        child: Text(
                          member['healthCardStatus'] as String,
                          overflow: TextOverflow.ellipsis,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13,
                            fontWeight: FontWeight.w600,
                            color: member['healthCardColor'] as Color,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 8),

          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(
                  child: Text(
                    'Consent Status',
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    member['consentStatus'] as String,
                    overflow: TextOverflow.ellipsis,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: member['consentColor'] as Color,
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 16),

          // Actions Row
          Row(
            children: [
              Expanded(
                child: Container(
                  height: 40,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    ),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: Colors.transparent,
                      shadowColor: Colors.transparent,
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                    ),
                    onPressed: () => _openMemberProfile(member),
                    child: Text(
                      isPending ? 'Resend Invite' : 'View Details',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              ),
              if (!isPending) ...[
                const SizedBox(width: 8),
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(color: const Color(0xFFCBC4D4)),
                  ),
                  child: IconButton(
                    tooltip: 'Edit Family Member',
                    padding: EdgeInsets.zero,
                    icon: const Icon(Icons.edit_outlined, size: 18, color: Color(0xFF28006D)),
                    onPressed: () async {
                      await Navigator.of(context).pushNamed(
                        AppRoutes.editFamilyMember,
                        arguments: {
                          ...member,
                          'originTabIndex': _originTabIndex(context),
                        },
                      );
                      if (mounted) await _syncFamilyMembers();
                    },
                  ),
                ),
              ],
              const SizedBox(width: 8),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFCBC4D4)),
                ),
                child: IconButton(
                  tooltip: 'Share & Permissions',
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.share_outlined, size: 18, color: Color(0xFF0B1C30)),
                  onPressed: () async {
                    await Navigator.of(context).pushNamed(
                      AppRoutes.memberPermissionsSharing,
                      arguments: {
                        ...member,
                        'originTabIndex': _originTabIndex(context),
                      },
                    );
                    if (mounted) await _syncFamilyMembers();
                  },
                ),
              ),
              const SizedBox(width: 8),
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: const Color(0xFFFFDAD6)),
                ),
                child: IconButton(
                  tooltip: isPending ? 'Cancel Invitation' : 'Remove Family Member',
                  padding: EdgeInsets.zero,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18, color: Color(0xFFBA1A1A)),
                  onPressed: () {
                    showDialog(
                      context: context,
                      builder: (ctx) => AlertDialog(
                        title: Text(
                          isPending ? 'Cancel Invitation' : 'Remove Family Member',
                          style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                        ),
                        content: Text(
                          isPending
                              ? 'Are you sure you want to cancel the pending invitation to $name?'
                              : 'Are you sure you want to remove $name from your family network?',
                          style: GoogleFonts.plusJakartaSans(fontSize: 14),
                        ),
                        actions: [
                          TextButton(
                            onPressed: () => Navigator.of(ctx).pop(),
                            child: Text('Keep', style: GoogleFonts.plusJakartaSans()),
                          ),
                          TextButton(
                            onPressed: () async {
                              Navigator.of(ctx).pop();
                              bool success = true;
                              if (isPending && member['invitationId'] != null) {
                                final res = await FamilyService.instance.cancelInvitation(member['invitationId']!);
                                success = res.isSuccess;
                              } else if (member['id'] != null) {
                                final res = await FamilyService.instance.removeFamilyMember(member['id']!);
                                success = res.isSuccess;
                              }
                              AppDataSyncManager.instance.notifyFamilyUpdated();
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      success
                                          ? (isPending ? 'Invitation cancelled' : 'Family member removed')
                                          : 'Operation processed.',
                                      style: GoogleFonts.plusJakartaSans(fontSize: 13),
                                    ),
                                    backgroundColor: success ? const Color(0xFF28006D) : const Color(0xFFBA1A1A),
                                    behavior: SnackBarBehavior.floating,
                                  ),
                                );
                              }
                            },
                            child: Text(
                              isPending ? 'Revoke' : 'Remove',
                              style: GoogleFonts.plusJakartaSans(color: const Color(0xFFBA1A1A), fontWeight: FontWeight.w700),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
