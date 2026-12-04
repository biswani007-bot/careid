import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:intl/intl.dart';

import '../../../../core/routing/app_routes.dart';
import '../../../../core/widgets/care_id_avatar_image.dart';
import '../../../../core/widgets/care_id_bottom_nav_bar.dart';
import '../../../profile/data/demo_patient_profile_store.dart';
import '../../data/qr_service.dart';

/// Page 18: Access History (Figma node 20:23450)
///
/// Displays authenticated QR scan audit history from GET /api/v1/qr/access-history.
class AccessHistoryPage extends StatefulWidget {
  const AccessHistoryPage({super.key});

  @override
  State<AccessHistoryPage> createState() => _AccessHistoryPageState();
}

class _AccessHistoryPageState extends State<AccessHistoryPage> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'All';

  bool _isLoading = true;
  String? _errorMessage;
  QrAccessHistoryResult? _historyResult;

  @override
  void initState() {
    super.initState();
    _loadAccessHistory();
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _loadAccessHistory() async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }

    final res = await QrService.instance.getAccessHistory();
    if (!mounted) return;

    if (res.isSuccess && res.data != null) {
      setState(() {
        _historyResult = res.data!;
        _isLoading = false;
        _errorMessage = null;
      });
    } else {
      setState(() {
        _isLoading = false;
        _errorMessage = res.errorMessage ??
            'Unable to load QR access history. Please try again.';
      });
    }
  }

  List<QrAccessHistoryItem> get _allItems => _historyResult?.items ?? const [];

  List<QrAccessHistoryItem> get _filteredItems {
    final query = _searchController.text.trim().toLowerCase();
    return _allItems.where((item) {
      final outcome = item.accessOutcome.toUpperCase();
      if (_selectedFilter == 'Granted' && outcome != 'GRANTED') {
        return false;
      }
      if (_selectedFilter == 'Blocked' && outcome == 'GRANTED') {
        return false;
      }

      if (query.isNotEmpty) {
        final viewerMatch = item.viewerIdentity.toLowerCase().contains(query);
        final statusMatch = item.qrStatus.toLowerCase().contains(query);
        final outcomeMatch = item.accessOutcome.toLowerCase().contains(query);
        final scopeMatch = item.disclosedFields
            .any((f) => _formatFieldLabel(f).toLowerCase().contains(query));
        return viewerMatch || statusMatch || outcomeMatch || scopeMatch;
      }
      return true;
    }).toList();
  }

  static String _formatFieldLabel(String key) {
    switch (key.trim()) {
      case 'fullName':
        return 'Full name';
      case 'careIdNumber':
        return 'CareID number';
      case 'dateOfBirth':
        return 'Date of birth';
      case 'bloodGroup':
        return 'Blood group';
      case 'gender':
        return 'Gender';
      case 'profilePhoto':
        return 'Profile photo';
      case 'mobileNumber':
        return 'Mobile number';
      case 'emailAddress':
        return 'Email address';
      case 'residentialAddress':
        return 'Residential address';
      default:
        return key;
    }
  }

  static String _formatOutcomeLabel(String outcome) {
    switch (outcome.toUpperCase()) {
      case 'GRANTED':
        return 'GRANTED';
      case 'BLOCKED_LOCAL_ENV':
        return 'BLOCKED (LOCAL ENV)';
      case 'DENIED_EXPIRED':
        return 'DENIED (EXPIRED)';
      case 'DENIED_REVOKED':
        return 'DENIED (REVOKED)';
      case 'DENIED_DISABLED':
        return 'DENIED (DISABLED)';
      case 'DENIED_INVALID':
        return 'DENIED (INVALID)';
      default:
        return outcome.toUpperCase();
    }
  }

  static String _formatTimestamp(DateTime? dt) {
    if (dt == null) return 'Unknown time';
    return DateFormat('dd MMM yyyy, hh:mm a').format(dt.toLocal());
  }

  void _onItemTapped(QrAccessHistoryItem item) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        final disclosedLabels = item.disclosedFields.isEmpty
            ? 'No fields disclosed'
            : item.disclosedFields.map(_formatFieldLabel).join(', ');
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'QR Scan Event Details',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 18,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
                const SizedBox(height: 12),
                _detailLine('Viewer', item.viewerIdentity),
                _detailLine('Timestamp', _formatTimestamp(item.scannedAt)),
                _detailLine('QR Status', item.qrStatus),
                _detailLine('Outcome', _formatOutcomeLabel(item.accessOutcome)),
                _detailLine('Disclosed Scope', disclosedLabels),
                if (item.tokenPreview != null &&
                    item.tokenPreview!.trim().isNotEmpty)
                  _detailLine('Token Ref', item.tokenPreview!.trim()),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _detailLine(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 116,
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF0B1C30),
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomPadding = 120.0 + MediaQuery.paddingOf(context).bottom;
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: Stack(
        children: [
          SafeArea(
            bottom: false,
            child: SingleChildScrollView(
              physics: const BouncingScrollPhysics(),
              padding: EdgeInsets.only(top: 72, bottom: bottomPadding),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 448),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),

                        // Section 1: Search and Filters
                        _buildSearchAndFilters(),

                        const SizedBox(height: 24),

                        // Section 2: Access History Timeline
                        _buildTimelineSection(),

                        const SizedBox(height: 16),

                        // Section 3: Real Backend Stats Bento Section
                        _buildStatsBentoSection(),

                        const SizedBox(height: 24),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),

          // Fixed Top App Bar
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            child: _buildTopAppBar(),
          ),

          // Persistent Unified Bottom Navigation Bar
          const Positioned(
            bottom: 0,
            left: 0,
            right: 0,
            child: CareIDBottomNavBar(currentIndex: 1),
          ),
        ],
      ),
    );
  }

  Widget _buildTopAppBar() {
    final topPadding = MediaQuery.paddingOf(context).top;
    return ClipRect(
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          constraints: BoxConstraints(minHeight: 64 + topPadding),
          padding: EdgeInsets.only(
            top: topPadding + 8,
            bottom: 8,
            left: 16,
            right: 16,
          ),
          decoration: BoxDecoration(
            color: const Color(0xFFF8F9FF).withValues(alpha: 0.90),
            border: Border(
              bottom: BorderSide(
                color: Colors.white.withValues(alpha: 0.8),
                width: 1.0,
              ),
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x05000000),
                blurRadius: 10,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  children: [
                    GestureDetector(
                      onTap: () => Navigator.of(context).pop(),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 40,
                        height: 40,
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
                        'Access History',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF0B1C30),
                          letterSpacing: -0.2,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Image.asset(
                      'assets/images/card_id_badge.png',
                      height: 20,
                      fit: BoxFit.contain,
                      errorBuilder: (_, __, ___) => const SizedBox.shrink(),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => Navigator.of(context).pushNamed(AppRoutes.profileSettingsHub),
                child: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: const Color(0xFFDCE9FF),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFF28006D).withValues(alpha: 0.10),
                      width: 2.0,
                    ),
                  ),
                  child: ClipOval(
                    child: ListenableBuilder(
                      listenable: DemoPatientProfileStore.instance,
                      builder: (context, _) => CareIDAvatarImage(
                        avatarUrl: DemoPatientProfileStore
                            .instance.currentProfile.avatarAsset,
                        width: 40,
                        height: 40,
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

  Widget _buildSearchAndFilters() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          height: 56,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFFCBC4D4),
              width: 1.0,
            ),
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
              const SizedBox(width: 18),
              SvgPicture.asset(
                'assets/icons/access_search.svg',
                width: 18,
                height: 18,
                colorFilter: const ColorFilter.mode(
                  Color(0xFF6B7280),
                  BlendMode.srcIn,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  onChanged: (_) => setState(() {}),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w400,
                    color: const Color(0xFF0B1C30),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search access logs...',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      fontWeight: FontWeight.w400,
                      color: const Color(0xFF6B7280),
                    ),
                    border: InputBorder.none,
                    contentPadding: EdgeInsets.zero,
                    isDense: true,
                  ),
                ),
              ),
              if (_searchController.text.isNotEmpty)
                GestureDetector(
                  onTap: () {
                    _searchController.clear();
                    setState(() {});
                  },
                  child: const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 14),
                    child: Icon(Icons.close, size: 18, color: Color(0xFF6B7280)),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              _buildFilterChip('All'),
              const SizedBox(width: 8),
              _buildFilterChip('Granted'),
              const SizedBox(width: 8),
              _buildFilterChip('Blocked'),
              const SizedBox(width: 8),
              _buildRefreshIconButton(),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterChip(String label) {
    final isSelected = _selectedFilter == label;
    return GestureDetector(
      onTap: () => setState(() => _selectedFilter = label),
      behavior: HitTestBehavior.opaque,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 20),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9999),
          gradient: isSelected
              ? const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [
                    Color(0xFFA44CFF),
                    Color(0xFF5B14B8),
                  ],
                )
              : null,
          color: isSelected ? null : const Color(0xFFE5EEFF),
        ),
        alignment: Alignment.center,
        child: Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: isSelected ? FontWeight.w600 : FontWeight.w500,
            color: isSelected ? Colors.white : const Color(0xFF494552),
          ),
        ),
      ),
    );
  }

  Widget _buildRefreshIconButton() {
    return GestureDetector(
      onTap: _loadAccessHistory,
      behavior: HitTestBehavior.opaque,
      child: Tooltip(
        message: 'Refresh Access History',
        child: Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 14),
          decoration: BoxDecoration(
            color: const Color(0xFFE5EEFF),
            borderRadius: BorderRadius.circular(9999),
          ),
          child: const Center(
            child: Icon(Icons.refresh_rounded, size: 18, color: Color(0xFF28006D)),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineSection() {
    final items = _filteredItems;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            SvgPicture.asset(
              'assets/icons/access_clock.svg',
              width: 18,
              height: 18,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Recent Activity',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF0B1C30),
                  height: 28 / 20,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),

        if (_isLoading)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 40),
            alignment: Alignment.center,
            child: Column(
              children: [
                const CircularProgressIndicator(color: Color(0xFF5B14B8)),
                const SizedBox(height: 12),
                Text(
                  'Loading QR access history...',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF494552),
                  ),
                ),
              ],
            ),
          )
        else if (_errorMessage != null)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFFFB4AB)),
            ),
            child: Column(
              children: [
                const Icon(Icons.wifi_off_rounded, size: 36, color: Color(0xFFBA1A1A)),
                const SizedBox(height: 10),
                Text(
                  _errorMessage!,
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    color: const Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 14),
                ElevatedButton.icon(
                  key: const Key('access_history_retry_button'),
                  onPressed: _loadAccessHistory,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: const Color(0xFF5B14B8),
                    foregroundColor: Colors.white,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(12),
                    ),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(
                    'Retry',
                    style: GoogleFonts.plusJakartaSans(fontWeight: FontWeight.w700),
                  ),
                ),
              ],
            ),
          )
        else if (items.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(color: const Color(0xFFCBC4D4)),
            ),
            alignment: Alignment.center,
            child: Text(
              _allItems.isEmpty
                  ? 'No QR access events recorded yet.'
                  : 'No access records match your filter.',
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 14,
                color: const Color(0xFF6B7280),
              ),
            ),
          )
        else
          ListView.builder(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            padding: EdgeInsets.zero,
            itemCount: items.length,
            itemBuilder: (context, index) {
              final item = items[index];
              final isLast = index == items.length - 1;
              return _buildTimelineItem(item, isLast);
            },
          ),
      ],
    );
  }

  Widget _buildTimelineItem(QrAccessHistoryItem item, bool isLast) {
    final isGranted = item.accessOutcome.toUpperCase() == 'GRANTED';
    final nodeBgColor = isGranted
        ? const Color(0xFF75F2FE)
        : (item.qrStatus == 'REVOKED'
            ? const Color(0xFF3F1D8B)
            : const Color(0xFFDCE9FF));
    final nodeIcon = isGranted
        ? Icons.verified_user_outlined
        : (item.qrStatus == 'REVOKED'
            ? Icons.block_rounded
            : Icons.shield_outlined);
    final nodeIconColor =
        item.qrStatus == 'REVOKED' && !isGranted
            ? Colors.white
            : const Color(0xFF0B1C30);

    final disclosedText = item.disclosedFields.isEmpty
        ? 'No fields disclosed'
        : item.disclosedFields.map(_formatFieldLabel).join(', ');

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 40,
            child: Column(
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: nodeBgColor,
                    shape: BoxShape.circle,
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D000000),
                        blurRadius: 1,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Center(
                    child: Icon(nodeIcon, size: 18, color: nodeIconColor),
                  ),
                ),
                if (!isLast)
                  Expanded(
                    child: Container(
                      width: 2,
                      margin: const EdgeInsets.symmetric(vertical: 4),
                      decoration: const BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [
                            Color(0xFFCBC4D4),
                            Color(0x00CBC4D4),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(height: 16),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Padding(
              padding: EdgeInsets.only(bottom: isLast ? 0 : 20),
              child: GestureDetector(
                onTap: () => _onItemTapped(item),
                behavior: HitTestBehavior.opaque,
                child: Container(
                  padding: const EdgeInsets.all(18),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.92),
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFCBC4D4),
                      width: 1.0,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x0D000000),
                        blurRadius: 2,
                        offset: Offset(0, 1),
                      ),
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
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  item.viewerIdentity,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF0B1C30),
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  'Disclosed: $disclosedText',
                                  maxLines: 3,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w400,
                                    color: const Color(0xFF494552),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),
                          _buildStatusBadge(item.qrStatus),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Container(
                        height: 1,
                        color: const Color(0xFFCBC4D4).withValues(alpha: 0.30),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        alignment: WrapAlignment.spaceBetween,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              SvgPicture.asset(
                                'assets/icons/access_timestamp_clock.svg',
                                width: 13,
                                height: 13,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _formatTimestamp(item.scannedAt),
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF7A7583),
                                ),
                              ),
                            ],
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: isGranted
                                  ? const Color(0xFFE8F8FA)
                                  : const Color(0xFFFFDAD8),
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              _formatOutcomeLabel(item.accessOutcome),
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: isGranted
                                    ? const Color(0xFF006D76)
                                    : const Color(0xFFBA1A1A),
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusBadge(String status) {
    final normalized = status.toUpperCase();
    Color bgColor;
    Color textColor;

    switch (normalized) {
      case 'ACTIVE':
        bgColor = const Color(0xFF75F2FE);
        textColor = const Color(0xFF006D76);
        break;
      case 'REVOKED':
        bgColor = const Color(0xFF3F1D8B);
        textColor = const Color(0xFFAB8EFD);
        break;
      case 'DISABLED':
        bgColor = const Color(0xFFFFDAD8);
        textColor = const Color(0xFFBA1A1A);
        break;
      case 'EXPIRED':
      default:
        bgColor = const Color(0xFFCBC4D4);
        textColor = const Color(0xFF494552);
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(9999),
      ),
      child: Text(
        normalized,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: textColor,
          letterSpacing: 0.5,
        ),
      ),
    );
  }

  Widget _buildStatsBentoSection() {
    final totalScans = _historyResult?.total ?? _allItems.length;
    final grantedScans = _allItems
        .where((e) => e.accessOutcome.toUpperCase() == 'GRANTED')
        .length;

    return Column(
      children: [
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF75F2FE),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Total QR Scans',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFF006D76).withValues(alpha: 0.85),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$totalScans',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF006D76),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SvgPicture.asset(
                'assets/icons/access_total_shared.svg',
                width: 20,
                height: 20,
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(22),
          decoration: BoxDecoration(
            color: const Color(0xFF3F1D8B),
            borderRadius: BorderRadius.circular(20),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Granted Views',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                        color: const Color(0xFFAB8EFD).withValues(alpha: 0.90),
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      '$grantedScans',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 32,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFFAB8EFD),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              SvgPicture.asset(
                'assets/icons/access_privacy_score.svg',
                width: 16,
                height: 20,
              ),
            ],
          ),
        ),
      ],
    );
  }
}
