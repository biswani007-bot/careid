import '../../data/services/careid_api_services.dart';
import 'package:flutter/material.dart';
import '../../core/constants/api_constants.dart';
import '../../core/network/api_client.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/theme/app_responsive.dart';
import '../../core/utils/appointment_metrics.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import 'live_queue_screen.dart';

/// Clinical appointment item matching Figma node 10:5164
class _OverviewAppointmentItem {
  final String id;
  final String patientName;
  final String patientAge;
  final String patientId;
  final String? photoUrl;
  final String status;
  final Color statusBg;
  final Color statusTextColor;
  final Color leftBarColor;
  final String timeAndType;
  final String? facility;
  final String? complaintPrefix;
  final String? complaintText;
  final IconData? complaintIcon;
  final List<_AppointmentTag> tags;
  final String secondaryActionLabel;
  final Color secondaryActionColor;
  String get primaryActionLabel => 'View Details';
  final Appointment rawAppointment;

  const _OverviewAppointmentItem({
    required this.id,
    required this.patientName,
    required this.patientAge,
    required this.patientId,
    this.photoUrl,
    required this.status,
    required this.statusBg,
    required this.statusTextColor,
    required this.leftBarColor,
    required this.timeAndType,
    this.facility,
    this.complaintPrefix,
    this.complaintText,
    this.complaintIcon,
    this.tags = const [],
    this.secondaryActionLabel = 'Reschedule',
    this.secondaryActionColor = const Color(0xFF006971),
    required this.rawAppointment,
  });
}

class _AppointmentTag {
  final String label;
  final Color bg;
  final Color textColor;
  final IconData? icon;
  final bool hasTealDot;

  const _AppointmentTag({
    required this.label,
    required this.bg,
    required this.textColor,
    this.icon,
    this.hasTealDot = false,
  });
}

class AppointmentsOverviewScreen extends StatefulWidget {
  const AppointmentsOverviewScreen({super.key});

  @override
  State<AppointmentsOverviewScreen> createState() =>
      _AppointmentsOverviewScreenState();
}

class _AppointmentsOverviewScreenState
    extends State<AppointmentsOverviewScreen> {
  int _selectedStatusTab = 0; // 0: Upcoming, 1: Completed, 2: Cancelled
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  DateTime _currentDate = DateTime.now();
  bool _filterBySelectedDate = true;
  String _visitTypeFilter = 'ALL'; // ALL, IN_PERSON, VIRTUAL
  bool _isOpeningLiveQueue = false;

  final List<Map<String, dynamic>> _statusTabs = [
    {'label': 'Upcoming', 'count': 0},
    {'label': 'Completed', 'count': 0},
    {'label': 'Cancelled', 'count': 0},
  ];

  List<_OverviewAppointmentItem> _allItems = [];
  bool _isLoading = true;
  bool _isVeterinarian = false;
  String? _errorMessage;

  @override
  void initState() {
    super.initState();
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
    _loadLiveAppointments();
  }

  Future<void> _loadLiveAppointments() async {
    final isVet = await SessionService().isVeterinarianSession();
    if (mounted) {
      setState(() {
        _isVeterinarian = isVet;
        _isLoading = !isVet;
        _errorMessage = null;
      });
    }
    if (isVet) {
      try {
        final vetApts = await PetService().getAssignedPetAppointments(limit: 50);
        final mappedVet = vetApts.map((a) {
          final shortId = a.petId.length >= 4
              ? a.petId.substring(0, 4).toUpperCase()
              : '0000';
          final petCode = '#PET-$shortId';
          final statusNorm = a.status.trim().toUpperCase();
          final isCompleted = statusNorm == 'COMPLETED';
          final isCancelled = statusNorm == 'CANCELLED' || statusNorm == 'NO_SHOW';
          final guardianText = (a.guardianName ?? '').trim().isNotEmpty
              ? 'Guardian: ${a.guardianName}'
              : 'Veterinary Companion';
          final reasonText = (a.reason ?? '').trim().isNotEmpty
              ? a.reason!
              : 'Veterinary Consultation';

          return _OverviewAppointmentItem(
            id: a.id,
            patientName: '${a.petName} (${a.species})',
            patientAge: a.species,
            patientId: petCode,
            photoUrl: null,
            status: a.status.isNotEmpty ? a.status : 'SCHEDULED',
            statusBg: isCompleted
                ? const Color(0xFFE1E3E4)
                : (isCancelled ? const Color(0xFFFFDAD6) : const Color(0xFF87F3FF)),
            statusTextColor: isCancelled
                ? const Color(0xFFBA1A1A)
                : const Color(0xFF001F23),
            leftBarColor: isCancelled
                ? const Color(0xFFBA1A1A)
                : (isCompleted ? const Color(0xFF494552) : const Color(0xFF006971)),
            timeAndType: '${a.appointmentDate} • ${a.startTime}–${a.endTime}',
            facility: guardianText,
            complaintPrefix: 'Reason: ',
            complaintText: reasonText,
            complaintIcon: Icons.pets_rounded,
            tags: const [
              _AppointmentTag(
                label: 'Veterinary Patient',
                bg: Color(0xFFEDEEEF),
                textColor: Color(0xFF494552),
                icon: Icons.verified_user_outlined,
              ),
            ],
            secondaryActionLabel: 'Reschedule',
            secondaryActionColor: const Color(0xFF006971),
            rawAppointment: Appointment(
              id: a.id,
              patient: Patient(
                id: a.petId,
                name: a.petName,
                age: 0,
                gender: a.species,
                bloodGroup: a.species,
                careId: petCode,
                clinicalSubjectType: 'PET',
              ),
              date: a.appointmentDate,
              time: a.startTime,
              type: 'Veterinary Visit',
              status: a.status,
              notes: a.reason ?? '',
            ),
          );
        }).toList();

        final todayStr = formatLocalCalendarDate(DateTime.now());
        final upcomingCount = mappedVet
            .where((i) =>
                isOnOrAfterCalendarDate(i.rawAppointment.date, todayStr) &&
                isUpcomingStatus(i.status))
            .length;
        final completedCount =
            mappedVet.where((i) => isCompletedStatus(i.status)).length;
        final cancelledCount =
            mappedVet.where((i) => isCancelledStatus(i.status)).length;

        if (mounted) {
          setState(() {
            _allItems = mappedVet;
            _statusTabs[0]['count'] = upcomingCount;
            _statusTabs[1]['count'] = completedCount;
            _statusTabs[2]['count'] = cancelledCount;
            _isLoading = false;
          });
        }
      } catch (e) {
        if (mounted) {
          setState(() {
            _errorMessage = 'Unable to load veterinary appointments.';
            _allItems = [];
            _isLoading = false;
          });
        }
      }
      return;
    }
    try {
      final List<AppointmentModel> allLive = [];
      final seenIds = <String>{};
      int page = 1;
      while (true) {
        final pageList = await AppointmentService().getMyAppointments(
          page: page,
          limit: 50,
        );
        if (pageList.isEmpty) break;
        for (final apt in pageList) {
          if (seenIds.add(apt.id)) {
            allLive.add(apt);
          }
        }
        if (pageList.length < 50 || page >= 100) break;
        page++;
      }

      if (!mounted) return;
      final mapped = allLive.map((apt) {
        final patientMap = apt.patientProfile ?? {};
        final patientUser = patientMap['user'] as Map<String, dynamic>? ?? {};
        final aptPatient = apt.patient;
        final aptPet = apt.pet;

        String patientName = 'Patient';
        String patientAge = '--';
        String gender = 'Unknown';
        if (aptPet != null) {
          final petName = aptPet['name']?.toString() ?? 'Pet';
          final species = aptPet['species']?.toString() ?? 'Animal';
          final breed = aptPet['breed']?.toString();
          gender = aptPet['gender']?.toString() ?? 'Unknown';
          patientName = '$petName ($species)';
          patientAge = breed ?? 'Pet';
        } else if (aptPatient != null) {
          final fn = aptPatient['firstName']?.toString() ?? '';
          final ln = aptPatient['lastName']?.toString() ?? '';
          gender = aptPatient['gender']?.toString() ?? 'Unknown';
          final fallbackName = '$fn $ln'.trim().isNotEmpty
              ? '$fn $ln'.trim()
              : (aptPatient['fullName']?.toString() ?? 'Patient');
          patientName = apt.displayPatientName.isNotEmpty
              ? apt.displayPatientName
              : fallbackName;
          final dobStr = aptPatient['dateOfBirth']?.toString();
          if (dobStr != null) {
            final dob = DateTime.tryParse(dobStr);
            if (dob != null) {
              final now = DateTime.now();
              int age = now.year - dob.year;
              if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
                age--;
              }
              if (age >= 0) patientAge = '${age}y';
            }
          }
        } else {
          final fallbackName = patientMap['fullName']?.toString() ??
              patientUser['fullName']?.toString() ??
              'Patient';
          patientName = apt.displayPatientName.isNotEmpty
              ? apt.displayPatientName
              : fallbackName;
        }

        final realPhoto = aptPatient?['photoUrl']?.toString() ??
            aptPatient?['profilePhotoUrl']?.toString() ??
            aptPatient?['avatarUrl']?.toString() ??
            patientMap['photoUrl']?.toString() ??
            patientMap['profilePhotoUrl']?.toString() ??
            patientUser['photoUrl']?.toString();
        final resolvedPhoto = PatientAvatarHelper.resolvePhotoUrl(realPhoto);

        final petIdStr = aptPet?['id']?.toString() ?? '';
        final mrnStr = aptPatient?['mrn']?.toString();
        final patientId = aptPet != null
            ? '#PET-${petIdStr.length >= 4 ? petIdStr.substring(0, 4).toUpperCase() : '0000'}'
            : (mrnStr?.isNotEmpty == true
                ? mrnStr!
                : (apt.patientProfileId != null
                    ? '#CID-${apt.patientProfileId!.substring(0, apt.patientProfileId!.length > 4 ? 4 : apt.patientProfileId!.length).toUpperCase()}'
                    : '#HV-${apt.appointmentNumber}'));

        final statusNorm = apt.status.trim().toUpperCase();
        final isCompleted = statusNorm == 'COMPLETED';
        final isCancelled = statusNorm == 'CANCELLED' || statusNorm == 'NO_SHOW';

        return _OverviewAppointmentItem(
          id: apt.id,
          patientName: patientName,
          patientAge: patientAge,
          patientId: patientId,
          photoUrl: resolvedPhoto,
          status: apt.status.isNotEmpty ? apt.status : 'SCHEDULED',
          statusBg: isCompleted
              ? const Color(0xFFE1E3E4)
              : (isCancelled ? const Color(0xFFFFDAD6) : const Color(0xFF87F3FF)),
          statusTextColor: isCancelled
              ? const Color(0xFFBA1A1A)
              : const Color(0xFF001F23),
          leftBarColor: isCancelled
              ? const Color(0xFFBA1A1A)
              : (isCompleted ? const Color(0xFF494552) : const Color(0xFF006971)),
          timeAndType: '${apt.startTime} (${apt.durationMinutes} min) • ${apt.type}',
          facility: apt.isVirtual
              ? 'Virtual Teleconsultation'
              : (apt.facility?['name']?.toString() ?? 'Facility unavailable'),
          complaintPrefix: 'Reason: ',
          complaintText: apt.reasonForVisit ?? apt.reason ?? (apt.bookedServiceName ?? 'Clinical Visit'),
          complaintIcon: Icons.medical_services_outlined,
          tags: [
            _AppointmentTag(
              label: aptPet != null
                  ? 'Veterinary Patient'
                  : (apt.isFamilyMember ? 'Family Member' : 'Verified Patient'),
              bg: const Color(0xFFEDEEEF),
              textColor: const Color(0xFF494552),
              icon: Icons.verified_user_outlined,
            ),
          ],
          secondaryActionLabel: 'Reschedule',
          secondaryActionColor: const Color(0xFF006971),
          rawAppointment: Appointment(
            id: apt.id,
            patient: Patient(
              id: apt.effectiveSubjectId ?? apt.patientProfileId ?? '',
              name: apt.subjectDisplayName.isNotEmpty
                  ? apt.subjectDisplayName
                  : patientName,
              age: int.tryParse(patientAge.replaceAll('y', '')) ?? 0,
              gender: gender,
              bloodGroup: aptPatient?['bloodGroup']?.toString() ?? 'Unknown',
              careId: patientId,
              avatarUrl: resolvedPhoto,
              clinicalSubjectType: apt.effectiveSubjectType,
              clinicalSubjectId: apt.effectiveSubjectId,
              familyMemberId: apt.familyMemberId,
              bookingAccountId: apt.effectiveBookingAccountId,
              guardianName: apt.isFamilyMember ? apt.guardianDisplayName : null,
              relationship: apt.familyMember?['relationship']?.toString(),
            ),
            time: apt.startTime,
            date: apt.appointmentDate,
            type: apt.type,
            status: apt.status,
          ),
        );
      }).toList();

      final todayStr = formatLocalCalendarDate(DateTime.now());
      final upcomingCount = mapped
          .where((i) =>
              isOnOrAfterCalendarDate(i.rawAppointment.date, todayStr) &&
              isUpcomingStatus(i.status))
          .length;
      final completedCount =
          mapped.where((i) => isCompletedStatus(i.status)).length;
      final cancelledCount =
          mapped.where((i) => isCancelledStatus(i.status)).length;

      setState(() {
        _allItems = mapped;
        _statusTabs[0]['count'] = upcomingCount;
        _statusTabs[1]['count'] = completedCount;
        _statusTabs[2]['count'] = cancelledCount;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _allItems = [];
        _statusTabs[0]['count'] = 0;
        _statusTabs[1]['count'] = 0;
        _statusTabs[2]['count'] = 0;
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  String _formatDisplayDate(DateTime date) {
    const months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];
    final now = DateTime.now();
    final isToday = date.year == now.year && date.month == now.month && date.day == now.day;
    final prefix = isToday ? 'Today • ' : '';
    return '$prefix${months[date.month - 1]} ${date.day}, ${date.year}';
  }

  List<_OverviewAppointmentItem> get _filteredItems {
    final selectedDateStr = formatLocalCalendarDate(_currentDate);
    final todayStr = formatLocalCalendarDate(DateTime.now());

    // Status filter: 0: Upcoming (>= today, non-terminal), 1: Completed, 2: Cancelled
    Iterable<_OverviewAppointmentItem> items = _allItems;
    if (_selectedStatusTab == 0) {
      items = items.where((i) =>
          isOnOrAfterCalendarDate(i.rawAppointment.date, todayStr) &&
          isUpcomingStatus(i.status));
    } else if (_selectedStatusTab == 1) {
      items = items.where((i) => isCompletedStatus(i.status));
    } else if (_selectedStatusTab == 2) {
      items = items.where((i) => isCancelledStatus(i.status));
    }

    // For Upcoming tab, show all qualifying upcoming appointments across dates
    // unless the doctor explicitly selects a calendar date filter.
    var baseList = (_selectedStatusTab == 0 && !_filterBySelectedDate)
        ? items.toList()
        : items.where((item) {
            return extractCalendarDate(item.rawAppointment.date) == selectedDateStr;
          }).toList();

    if (_visitTypeFilter == 'VIRTUAL') {
      baseList = baseList.where((item) {
        final t = item.rawAppointment.type.toUpperCase();
        final f = (item.facility ?? '').toUpperCase();
        return t.contains('VIDEO') ||
            t.contains('TELE') ||
            t.contains('VIRTUAL') ||
            f.contains('VIRTUAL');
      }).toList();
    } else if (_visitTypeFilter == 'IN_PERSON') {
      baseList = baseList.where((item) {
        final t = item.rawAppointment.type.toUpperCase();
        final f = (item.facility ?? '').toUpperCase();
        return !t.contains('VIDEO') &&
            !t.contains('TELE') &&
            !t.contains('VIRTUAL') &&
            !f.contains('VIRTUAL');
      }).toList();
    }

    if (_searchQuery.isEmpty) return baseList;
    return baseList.where((item) {
      final nameMatches = item.patientName.toLowerCase().contains(_searchQuery);
      final idMatches = item.patientId.toLowerCase().contains(_searchQuery);
      final procMatches = item.timeAndType.toLowerCase().contains(_searchQuery);
      return nameMatches || idMatches || procMatches;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: _buildTopAppBar(context),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF7ED), // rgb(255, 247, 237)
              Color(0xFFF5F3FF), // rgb(245, 243, 255)
            ],
            stops: [0.0, 0.5],
          ),
        ),
        child: RefreshIndicator(
          color: const Color(0xFF28006D),
          onRefresh: _loadLiveAppointments,
          child: SingleChildScrollView(
            physics: const AlwaysScrollableScrollPhysics(
              parent: BouncingScrollPhysics(),
            ),
            padding: EdgeInsets.only(bottom: AppResponsive.bottomNavClearance(context)),
          child: Container(
            color: const Color(0xFFF8F9FA),
            padding: EdgeInsets.symmetric(
              horizontal: AppResponsive.horizontalPadding(context),
              vertical: 16,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Bar (Figma Node 10:5167)
                _buildHeaderBar(context),
                const SizedBox(height: 12),

                // SmartQueue quick access (Availability & Live Queue)
                if (!_isVeterinarian) ...[
                  _buildSmartQueueActionsRow(context),
                  const SizedBox(height: 10),
                  _buildCancelDayButton(context),
                  const SizedBox(height: 14),
                ],

                // Status Filter Chips (Figma Node 10:5178)
                _buildStatusFilterChips(),
                const SizedBox(height: 16),

                // Top Context Card (Date Selector & Compact Search) (Figma Node 10:5194)
                _buildTopContextCard(),
                const SizedBox(height: 16),

                // Appointment Cards List (Figma Node 10:5213)
                _buildAppointmentCardsList(),
                const SizedBox(height: 16),

                // Bottom Summary & Sync Banner (Figma Node 10:5337)
                _buildBottomSummaryCard(context),
              ],
            ),
          ),
        ),
        ),
      ),
      bottomNavigationBar: AppBottomNav(
        currentIndex: 2,
        isVeterinarian: _isVeterinarian,
      ),
    );
  }

  // --- Top App Bar (Figma Node 10:5354) ---
  PreferredSizeWidget _buildTopAppBar(BuildContext context) {
    return PreferredSize(
      preferredSize: const Size.fromHeight(64),
      child: Container(
        decoration: const BoxDecoration(
          color: Color(0xFFF3F4F5),
          border: Border(
            bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1.0),
          ),
          boxShadow: [
            BoxShadow(
              color: Color(0x0D000000), // rgba(0,0,0,0.05)
              blurRadius: 1,
              offset: Offset(0, 1),
            ),
          ],
        ),
        child: SafeArea(
          bottom: false,
          child: Container(
            height: 64,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Stack(
              alignment: Alignment.center,
              children: [
                // Left: Back button
                Positioned(
                  left: 0,
                  child: GestureDetector(
                    onTap: () => Navigator.maybePop(context),
                    child: Container(
                      width: 40,
                      height: 40,
                      alignment: Alignment.center,
                      child: const Icon(
                        Icons.arrow_back_ios_new_rounded,
                        size: 18,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                  ),
                ),

                // Center: Exact CareID Logo
                Center(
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

                // Right: Bell + Doctor Avatar
                Positioned(
                  right: 0,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Bell Icon Button
                      GestureDetector(
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.notificationCenter,
                        ),
                        child: Container(
                          width: 40,
                          height: 40,
                          alignment: Alignment.center,
                          child: const Icon(
                            Icons.notifications_none_rounded,
                            size: 22,
                            color: Color(0xFF28006D),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Doctor Profile Avatar
                      GestureDetector(
                        onTap: () => Navigator.pushNamed(
                          context,
                          AppRoutes.doctorProfile,
                        ),
                        child: Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFE1E3E4),
                              width: 2.0,
                            ),
                          ),
                          child: const ClipOval(
                            child: DoctorAvatarWidget(size: 36),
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
      ),
    );
  }

  // --- Header Bar (Figma Node 10:5167) ---
  Widget _buildHeaderBar(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        // Left: Back circle button + Title & Subtitle
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
            GestureDetector(
              onTap: () => Navigator.maybePop(context),
              child: Container(
                width: 40,
                height: 40,
                decoration: const BoxDecoration(
                  color: Color(0xFFEDEEEF),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.arrow_back_rounded,
                  size: 18,
                  color: Color(0xFF191C1D),
                ),
              ),
            ),
            const SizedBox(width: 8),
            Flexible(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    _isVeterinarian ? 'Pet Appointments' : 'Clinical Appointments',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: AppResponsive.sectionHeadingSize(context),
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                      letterSpacing: -0.5,
                      color: const Color(0xFF191C1D),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    _isVeterinarian
                        ? 'Veterinary Triage & Schedule Flow'
                        : 'Triage & Schedule Flow',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      fontWeight: FontWeight.w500,
                      height: 1.33,
                      letterSpacing: 0.5,
                      color: Color(0xFF006971),
                    ),
                  ),
                ],
              ),
            ),
          ],
          ),
        ),
        const SizedBox(width: 8),

        // Right: Filter Preferences Button
        GestureDetector(
          onTap: _openFilterPreferencesSheet,
          child: Stack(
            clipBehavior: Clip.none,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: (_visitTypeFilter != 'ALL' || !_filterBySelectedDate)
                      ? const Color(0xFFEDE9FE)
                      : const Color(0xFFEDEEEF),
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: Icon(
                  Icons.tune_rounded,
                  size: 18,
                  color: (_visitTypeFilter != 'ALL' || !_filterBySelectedDate)
                      ? const Color(0xFF5B14B8)
                      : const Color(0xFF191C1D),
                ),
              ),
              if (_visitTypeFilter != 'ALL' || !_filterBySelectedDate)
                Positioned(
                  top: 2,
                  right: 2,
                  child: Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: Color(0xFF5B14B8),
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSmartQueueActionsRow(BuildContext context) {
    return Row(
      children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: () => Navigator.pushNamed(context, AppRoutes.scheduleSlots),
            style: OutlinedButton.styleFrom(
              foregroundColor: const Color(0xFF28006D),
              backgroundColor: Colors.white,
              side: const BorderSide(color: Color(0xFFCBC4D4)),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: const Icon(Icons.calendar_month_rounded, size: 17),
            label: const Text(
              'Availability',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ElevatedButton.icon(
            onPressed: _isOpeningLiveQueue ? null : _openLiveQueuePicker,
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF006971),
              foregroundColor: Colors.white,
              elevation: 0,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            icon: _isOpeningLiveQueue
                ? const SizedBox(
                    width: 15,
                    height: 15,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.queue_rounded, size: 17),
            label: const Text(
              'Live Queue',
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static const List<String> _bulkCancelReasons = [
    'Physician Availability / Emergency',
    'Emergency Clinical Duty',
    'Patient Mutual Request',
    'Clinical Schedule Conflict',
    'Facility / Equipment Unavailable',
    'Other Administrative Reason',
  ];

  Widget _buildCancelDayButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: () => _openCancelDayAppointmentsDialog(context),
        style: OutlinedButton.styleFrom(
          foregroundColor: const Color(0xFFBA1A1A),
          backgroundColor: Colors.white,
          side: const BorderSide(color: Color(0xFFFFB4AB)),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: const Icon(Icons.event_busy_rounded, size: 17),
        label: Text(
          'Cancel Day Appointments (${_formatDisplayDate(_currentDate).replaceFirst('Today, ', '')})',
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 13,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }

  Future<void> _openCancelDayAppointmentsDialog(BuildContext context) async {
    final targetDateStr = formatLocalCalendarDate(_currentDate);
    final api = AppointmentService();

    int eligibleCount = 0;
    int protectedCount = 0;
    try {
      final preview = await api.cancelDayAppointments(
        date: targetDateStr,
        cancellationReason: _bulkCancelReasons.first,
        dryRun: true,
      );
      eligibleCount = (preview['eligibleCount'] as num?)?.toInt() ?? 0;
      protectedCount =
          (preview['protectedInProgressCount'] as num?)?.toInt() ?? 0;
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Could not preview day appointments: $e'),
          backgroundColor: const Color(0xFFBA1A1A),
          behavior: SnackBarBehavior.floating,
        ),
      );
      return;
    }

    if (!mounted) return;
    String selectedReason = _bulkCancelReasons.first;
    final remarksController = TextEditingController();
    bool isSubmitting = false;

    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      barrierDismissible: !isSubmitting,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Row(
            children: [
              Icon(Icons.event_busy_rounded, color: Color(0xFFBA1A1A)),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Cancel Day Appointments',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  "You're about to cancel all eligible appointments for this date. Affected patients will be notified.",
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    color: Color(0xFF494552),
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFDAD6).withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Date: $targetDateStr',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Eligible to cancel: $eligibleCount',
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFFBA1A1A),
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (protectedCount > 0)
                        Text(
                          'Protected (in progress): $protectedCount',
                          style: const TextStyle(fontSize: 12),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                DropdownButtonFormField<String>(
                  value: selectedReason,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Cancellation Reason',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: _bulkCancelReasons
                      .map((r) => DropdownMenuItem(
                            value: r,
                            child: Text(
                              r,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(fontSize: 13),
                            ),
                          ))
                      .toList(),
                  onChanged: isSubmitting
                      ? null
                      : (v) {
                          if (v != null) {
                            setDialogState(() => selectedReason = v);
                          }
                        },
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: remarksController,
                  enabled: !isSubmitting,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Optional Explanation',
                    hintText: 'Shown to affected patients if appropriate',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed:
                  isSubmitting ? null : () => Navigator.of(dialogCtx).pop(),
              child: const Text('Keep Appointments'),
            ),
            ElevatedButton(
              onPressed: (isSubmitting || eligibleCount == 0)
                  ? null
                  : () async {
                      setDialogState(() => isSubmitting = true);
                      try {
                        final res = await api.cancelDayAppointments(
                          date: targetDateStr,
                          cancellationReason: selectedReason,
                          remarks: remarksController.text.trim(),
                          dryRun: false,
                        );
                        if (dialogCtx.mounted) {
                          Navigator.of(dialogCtx).pop(res);
                        }
                      } catch (e) {
                        if (dialogCtx.mounted) {
                          setDialogState(() => isSubmitting = false);
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Bulk cancellation failed: $e'),
                              backgroundColor: const Color(0xFFBA1A1A),
                              behavior: SnackBarBehavior.floating,
                            ),
                          );
                        }
                      }
                    },
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFBA1A1A),
                foregroundColor: Colors.white,
              ),
              child: isSubmitting
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(
                        strokeWidth: 2,
                        color: Colors.white,
                      ),
                    )
                  : const Text('Cancel All'),
            ),
          ],
        ),
      ),
    );
    remarksController.dispose();

    if (result != null && mounted) {
      final cancelled = (result['cancelledCount'] as num?)?.toInt() ?? 0;
      final protected =
          (result['protectedInProgressCount'] as num?)?.toInt() ?? 0;
      final blocked = (result['slotsBlockedCount'] as num?)?.toInt() ?? 0;
      final notified = (result['notificationsQueued'] as num?)?.toInt() ?? 0;
      await _loadLiveAppointments();
      if (!mounted) return;
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Cancellation Summary'),
          content: Text(
            'Date: $targetDateStr\n'
            'Appointments cancelled: $cancelled\n'
            'Protected (in progress): $protected\n'
            'Slots blocked: $blocked\n'
            'Notifications queued: $notified',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Done'),
            ),
          ],
        ),
      );
    }
  }

  Future<void> _openFilterPreferencesSheet() async {
    String selectedType = _visitTypeFilter;
    bool selectedDateOnly = _filterBySelectedDate;

    await showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Filter Appointments',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 12),
                const Text(
                  'Consultation Type',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  children: [
                    ChoiceChip(
                      label: const Text('All Types'),
                      selected: selectedType == 'ALL',
                      onSelected: (_) => setSheetState(() => selectedType = 'ALL'),
                    ),
                    ChoiceChip(
                      label: const Text('In-Person'),
                      selected: selectedType == 'IN_PERSON',
                      onSelected: (_) => setSheetState(() => selectedType = 'IN_PERSON'),
                    ),
                    ChoiceChip(
                      label: const Text('Video / Virtual'),
                      selected: selectedType == 'VIRTUAL',
                      onSelected: (_) => setSheetState(() => selectedType = 'VIRTUAL'),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text(
                    'Selected Date Only',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: const Text(
                    'Turn off to view all upcoming dates together',
                    style: TextStyle(fontSize: 12),
                  ),
                  value: selectedDateOnly,
                  onChanged: (v) => setSheetState(() => selectedDateOnly = v),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () {
                          setState(() {
                            _visitTypeFilter = 'ALL';
                            _filterBySelectedDate = true;
                          });
                          Navigator.pop(ctx);
                        },
                        child: const Text('Reset'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: ElevatedButton(
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF28006D),
                          foregroundColor: Colors.white,
                        ),
                        onPressed: () {
                          setState(() {
                            _visitTypeFilter = selectedType;
                            _filterBySelectedDate = selectedDateOnly;
                          });
                          Navigator.pop(ctx);
                        },
                        child: const Text('Apply Filters'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _openLiveQueuePicker() async {
    setState(() => _isOpeningLiveQueue = true);
    try {
      final now = DateTime.now();
      final fromDate = now.toIso8601String().split('T').first;
      final toDate = now.add(const Duration(days: 30)).toIso8601String().split('T').first;

      final res = await ApiClient().get<Map<String, dynamic>>(
        ApiConstants.schedulesMeSlots,
        queryParameters: {'fromDate': fromDate, 'toDate': toDate},
      );
      final payload = res.data ?? <String, dynamic>{};
      final rawSlots = (payload['slots'] as List<dynamic>? ?? [])
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .where((s) =>
              (s['slotMode']?.toString().toUpperCase() ?? '') ==
                  'CONSULTATION_WINDOW' &&
              (s['status']?.toString().toUpperCase() ?? '') != 'CANCELLED')
          .toList();

      if (!mounted) return;

      if (rawSlots.isEmpty) {
        await showModalBottomSheet<void>(
          context: context,
          backgroundColor: Colors.white,
          shape: const RoundedRectangleBorder(
            borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
          ),
          builder: (ctx) => SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'No Consultation Windows Found',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 17,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                  const SizedBox(height: 8),
                  const Text(
                    'Live Queue is available for Consultation Window slots. '
                    'Create or enable a Consultation Window in Availability Management.',
                    style: TextStyle(fontSize: 13, color: Color(0xFF494552)),
                  ),
                  const SizedBox(height: 16),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF28006D),
                        foregroundColor: Colors.white,
                      ),
                      onPressed: () {
                        Navigator.pop(ctx);
                        Navigator.pushNamed(context, AppRoutes.scheduleSlots);
                      },
                      icon: const Icon(Icons.calendar_month_rounded, size: 18),
                      label: const Text('Manage Availability'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
        return;
      }

      if (rawSlots.length == 1) {
        final w = rawSlots.first;
        final slotId = w['id']?.toString() ?? '';
        final label = '${w['startTime'] ?? ''}–${w['endTime'] ?? ''}';
        await Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => LiveQueueScreen(slotId: slotId, windowLabel: label),
          ),
        );
        return;
      }

      await showModalBottomSheet<void>(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Select Consultation Window',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 10),
                Flexible(
                  child: ListView.separated(
                    shrinkWrap: true,
                    itemCount: rawSlots.length,
                    separatorBuilder: (_, _) => const Divider(height: 1),
                    itemBuilder: (_, idx) {
                      final w = rawSlots[idx];
                      final slotId = w['id']?.toString() ?? '';
                      final date = (w['slotDate']?.toString() ?? '').split('T').first;
                      final timeRange = '${w['startTime'] ?? ''}–${w['endTime'] ?? ''}';
                      final booked = (w['bookedCount'] as num?)?.toInt() ?? 0;
                      final maxCap = (w['maxCapacity'] as num?)?.toInt() ?? 1;
                      final qStatus = w['queueStatus']?.toString().toUpperCase() ?? 'NOT_STARTED';
                      return ListTile(
                        contentPadding: EdgeInsets.zero,
                        leading: const CircleAvatar(
                          backgroundColor: Color(0xFFE6F4F4),
                          child: Icon(Icons.queue_rounded, color: Color(0xFF006971), size: 18),
                        ),
                        title: Text(
                          '$date · $timeRange',
                          style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(
                          'Booked $booked/$maxCap · $qStatus',
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right_rounded),
                        onTap: () {
                          Navigator.pop(ctx);
                          Navigator.push(
                            context,
                            MaterialPageRoute(
                              builder: (_) => LiveQueueScreen(
                                slotId: slotId,
                                windowLabel: timeRange,
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Unable to load consultation windows: $e'),
            backgroundColor: Colors.red,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _isOpeningLiveQueue = false);
    }
  }

  // --- Status Filter Chips (Figma Node 10:5178) ---
  Widget _buildStatusFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      physics: const BouncingScrollPhysics(),
      child: Row(
        children: List.generate(_statusTabs.length, (index) {
          final tab = _statusTabs[index];
          final bool isSelected = _selectedStatusTab == index;

          return Padding(
            padding: EdgeInsets.only(right: index < _statusTabs.length - 1 ? 8 : 0),
            child: isSelected
                ? GestureDetector(
                    onTap: () => setState(() => _selectedStatusTab = index),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                        ),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tab['label'] as String,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                              letterSpacing: 0.1,
                              color: Colors.white,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                      height: 20,
                      decoration: const BoxDecoration(
                        color: Color(0x33FFFFFF), // rgba(255,255,255,0.2)
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        '${tab['count']}',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          height: 1.33,
                          letterSpacing: 0.5,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            )
                : GestureDetector(
                    onTap: () => setState(() => _selectedStatusTab = index),
                    child: Container(
                      constraints: const BoxConstraints(minHeight: 38),
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDEEEF),
                        borderRadius: BorderRadius.circular(9999),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            tab['label'] as String,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                              height: 1.35,
                              letterSpacing: 0.1,
                              color: Color(0xFF494552),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            constraints: const BoxConstraints(minWidth: 20, minHeight: 20),
                            padding: const EdgeInsets.symmetric(horizontal: 5),
                            decoration: const BoxDecoration(
                              color: Color(0xFFD9DADB),
                              shape: BoxShape.circle,
                            ),
                            alignment: Alignment.center,
                            child: Text(
                              '${tab['count']}',
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                height: 1.33,
                                letterSpacing: 0.5,
                                color: Color(0xFF494552),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
          );
        }),
      ),
    );
  }

  // --- Top Context Card (Date Selector & Compact Search) (Figma Node 10:5194) ---
  Widget _buildTopContextCard() {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 1,
            offset: Offset(0, 1),
          ),
        ],
      ),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Date Navigator Row (Figma Node 10:5195)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Previous Day Button
              GestureDetector(
                onTap: () {
                  setState(() {
                    _currentDate = _currentDate.subtract(
                      const Duration(days: 1),
                    );
                    _filterBySelectedDate = true;
                  });
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3F4F5),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.chevron_left_rounded,
                    size: 18,
                    color: Color(0xFF494552),
                  ),
                ),
              ),

              // Calendar Icon & Current Date
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.calendar_today_rounded,
                        size: 16,
                        color: Color(0xFF006971),
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          (_selectedStatusTab == 0 && !_filterBySelectedDate)
                              ? 'All Upcoming Dates'
                              : _formatDisplayDate(_currentDate),
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.35,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Next Day Button
              GestureDetector(
                onTap: () {
                  setState(() {
                    _currentDate = _currentDate.add(const Duration(days: 1));
                    _filterBySelectedDate = true;
                  });
                },
                child: Container(
                  width: 32,
                  height: 32,
                  decoration: const BoxDecoration(
                    color: Color(0xFFF3F4F5),
                    shape: BoxShape.circle,
                  ),
                  alignment: Alignment.center,
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 18,
                    color: Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Compact Search Input (Figma Node 10:5208)
          Container(
            height: 42,
            decoration: BoxDecoration(
              color: const Color(0xFFF3F4F5),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                const SizedBox(width: 14),
                const Icon(
                  Icons.search_rounded,
                  size: 18,
                  color: Color(0xFF7A7583),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: TextField(
                    controller: _searchController,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      color: Color(0xFF191C1D),
                    ),
                    decoration: const InputDecoration(
                      hintText:
                          'Search appointments by patient, ID, or procedure...',
                      hintStyle: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF7A7583),
                      ),
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(vertical: 10),
                    ),
                  ),
                ),
                if (_searchQuery.isNotEmpty)
                  GestureDetector(
                    onTap: () => _searchController.clear(),
                    child: const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 8),
                      child: Icon(
                        Icons.clear_rounded,
                        size: 16,
                        color: Color(0xFF7A7583),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Appointment Cards List (Figma Node 10:5213) ---
  Widget _buildAppointmentCardsList() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 20),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, size: 36, color: Color(0xFFDC2626)),
            const SizedBox(height: 10),
            const Text(
              'Unable to load appointments',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191C1D),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 13,
                color: Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: _loadLiveAppointments,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final items = _filteredItems;

    if (items.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 36),
        alignment: Alignment.center,
        child: Text(
          _searchQuery.isEmpty
              ? 'No appointments scheduled for this date.'
              : 'No matching appointments found',
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            color: Color(0xFF7A7583),
          ),
        ),
      );
    }

    return Column(
      children: items.map((item) {
        return Padding(
          padding: const EdgeInsets.only(bottom: 16),
          child: _buildAppointmentCard(item),
        );
      }).toList(),
    );
  }

  // Individual Appointment Card
  Widget _buildAppointmentCard(_OverviewAppointmentItem item) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            blurRadius: 2,
            offset: Offset(0, 1),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Left Accent Bar (Figma Node 10:5215)
            Container(width: 6, color: item.leftBarColor),

            // Card Body Content
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Patient Identity & Status Row (Figma Node 10:5216)
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Avatar
                        PatientAvatarHelper.buildAvatar(
                          name: item.patientName,
                          photoUrl: item.photoUrl,
                          radius: 24,
                          backgroundColor: const Color(0xFFE8DDFF),
                          textColor: const Color(0xFF28006D),
                        ),
                        const SizedBox(width: 12),

                        // Name, Age Badge & ID
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      item.patientName,
                                      style: const TextStyle(
                                        fontFamily: 'Plus Jakarta Sans',
                                        fontSize: 16,
                                        fontWeight: FontWeight.w600,
                                        height: 1.5,
                                        color: Color(0xFF191C1D),
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEDEEEF),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: Text(
                                      item.patientAge,
                                      style: const TextStyle(
                                        fontFamily: 'Plus Jakarta Sans',
                                        fontSize: 12,
                                        fontWeight: FontWeight.w500,
                                        height: 1.33,
                                        letterSpacing: 0.5,
                                        color: Color(0xFF494552),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item.patientId,
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  height: 1.33,
                                  letterSpacing: 0.5,
                                  color: Color(0xFF7A7583),
                                ),
                              ),
                            ],
                          ),
                        ),

                        // Status Badge
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: item.statusBg,
                            borderRadius: BorderRadius.circular(9999),
                          ),
                          child: Text(
                            item.status,
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              height: 1.33,
                              letterSpacing: 0.5,
                              color: item.statusTextColor,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    // Time & Facility Info Box (Figma Node 10:5231)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F4F5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          // Time & Type
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Padding(
                                padding: EdgeInsets.only(top: 2),
                                child: Icon(
                                  Icons.access_time_rounded,
                                  size: 15,
                                  color: Color(0xFF191C1D),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  item.timeAndType,
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w500,
                                    height: 1.43,
                                    letterSpacing: 0.1,
                                    color: Color(0xFF191C1D),
                                  ),
                                ),
                              ),
                            ],
                          ),

                          // Facility (if present)
                          if (item.facility != null) ...[
                            const SizedBox(height: 6),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.center,
                              children: [
                                const Icon(
                                  Icons.apartment_rounded,
                                  size: 14,
                                  color: Color(0xFF494552),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    item.facility!,
                                    style: const TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w400,
                                      height: 1.43,
                                      color: Color(0xFF494552),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),

                    // Chief Complaint / Reason (if present)
                    if (item.complaintText != null) ...[
                      const SizedBox(height: 10),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (item.complaintIcon != null)
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                item.complaintIcon!,
                                size: 15,
                                color: const Color(0xFF494552),
                              ),
                            ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: RichText(
                              text: TextSpan(
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 14,
                                  height: 1.25,
                                ),
                                children: [
                                  if (item.complaintPrefix != null)
                                    TextSpan(
                                      text: item.complaintPrefix,
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w500,
                                        color: Color(0xFF191C1D),
                                      ),
                                    ),
                                  TextSpan(
                                    text: item.complaintText,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w400,
                                      color: Color(0xFF494552),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],

                    // Tags & Referral (Figma Node 10:5247)
                    if (item.tags.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: item.tags.map((tag) {
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: tag.bg,
                              borderRadius: BorderRadius.circular(9999),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (tag.hasTealDot) ...[
                                  Container(
                                    width: 8,
                                    height: 8,
                                    decoration: const BoxDecoration(
                                      color: Color(0xFF006971),
                                      shape: BoxShape.circle,
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                ] else if (tag.icon != null) ...[
                                  Icon(
                                    tag.icon!,
                                    size: 13,
                                    color: tag.textColor,
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                Text(
                                  tag.label,
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    height: 1.33,
                                    letterSpacing: 0.5,
                                    color: tag.textColor,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],

                    // Action Buttons (Figma Node 10:5256)
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        // Secondary Button (Reschedule / Review Request)
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                AppRoutes.rescheduleAppointment,
                                arguments: item.rawAppointment,
                              );
                            },
                            child: Container(
                              height: 40,
                              decoration: BoxDecoration(
                                color: const Color(0xFFEDEEEF),
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                item.secondaryActionLabel,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.1,
                                  color: item.secondaryActionColor,
                                ),
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),

                        // Primary Button (View Details)
                        Expanded(
                          child: GestureDetector(
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                AppRoutes.appointmentDetails,
                                arguments: item.rawAppointment,
                              );
                            },
                            child: Container(
                              height: 40,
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
                              ),
                              alignment: Alignment.center,
                              child: Text(
                                item.primaryActionLabel,
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 14,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 0.1,
                                  color: Colors.white,
                                ),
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
          ],
        ),
      ),
    );
  }

  Widget _buildAvatarFallback(String name) {
    final initials = name
        .split(' ')
        .where((e) => e.isNotEmpty)
        .take(2)
        .map((e) => e[0])
        .join();
    return Container(
      color: const Color(0xFFEDEEEF),
      alignment: Alignment.center,
      child: Text(
        initials,
        style: const TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 16,
          fontWeight: FontWeight.w600,
          color: Color(0xFF28006D),
        ),
      ),
    );
  }

  // --- Bottom Summary & Sync Banner (Figma Node 10:5337) ---
  Widget _buildBottomSummaryCard(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: const Color(0xFFE7E8E9),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              // Icon Container
              Container(
                width: 35,
                height: 36,
                decoration: const BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                ),
                alignment: Alignment.center,
                child: const Icon(
                  Icons.assignment_turned_in_outlined,
                  size: 18,
                  color: Color(0xFF191C1D),
                ),
              ),
              const SizedBox(width: 10),

              // Title and Subtitle (Dynamic caseload for selected date)
              Expanded(
                child: Builder(
                  builder: (context) {
                    final selectedDateStr = formatLocalCalendarDate(_currentDate);
                    final caseloadCount = _allItems
                        .where(
                          (i) =>
                              extractCalendarDate(i.rawAppointment.date) ==
                                  selectedDateStr &&
                              isEligibleDailyStatus(i.status),
                        )
                        .length;
                    final caseloadSubtitle = _isLoading
                        ? 'Loading scheduled visits...'
                        : (_errorMessage != null
                            ? 'Caseload unavailable'
                            : formatCaseloadSummary(caseloadCount));
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          "Today's Caseload",
                          style: TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            height: 1.25,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          caseloadSubtitle,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                            height: 1.33,
                            letterSpacing: 0.5,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ],
                    );
                  },
                ),
              ),

              // Cyan indicator dot (Figma Node 10:5348)
              Container(
                width: 10,
                height: 10,
                decoration: const BoxDecoration(
                  color: Color(0xFF76F1FF),
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Sync with Hospital EHR Button (Figma Node 10:5349)
          GestureDetector(
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text('Hospital EHR synced successfully'),
                  duration: Duration(seconds: 2),
                  backgroundColor: Color(0xFF28006D),
                ),
              );
            },
            child: Container(
              constraints: const BoxConstraints(minHeight: 44),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                ),
                borderRadius: BorderRadius.circular(9999),
              ),
              child: const Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.sync_rounded, size: 16, color: Colors.white),
                  SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      'Sync with Hospital EHR',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        height: 1.35,
                        letterSpacing: 0.1,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 10),

          // Upcoming Dates / Return to Today Control (placed below Sync with Hospital EHR)
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              key: const Key('schedule_upcoming_dates_btn'),
              onPressed: () {
                setState(() {
                  if (_selectedStatusTab == 0 && _filterBySelectedDate) {
                    _filterBySelectedDate = false;
                  } else {
                    _selectedStatusTab = 0;
                    _currentDate = DateTime.now();
                    _filterBySelectedDate = true;
                  }
                });
              },
              style: OutlinedButton.styleFrom(
                foregroundColor: const Color(0xFF28006D),
                side: const BorderSide(color: Color(0xFFD0C4E8)),
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(9999),
                ),
              ),
              icon: Icon(
                (_selectedStatusTab == 0 && !_filterBySelectedDate)
                    ? Icons.today_rounded
                    : Icons.date_range_rounded,
                size: 16,
              ),
              label: Text(
                (_selectedStatusTab == 0 && !_filterBySelectedDate)
                    ? "Back to Today's Appointments"
                    : 'Upcoming Dates',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
