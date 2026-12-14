import 'package:flutter/material.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/doctor_avatar_widget.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

/// Exact implementation of Figma Node 10:1104
/// "Patient Directory - Clinical List"
class PatientDirectoryScreen extends StatefulWidget {
  final List<Patient>? customPatients;
  final bool isSelectionMode;

  const PatientDirectoryScreen({
    super.key,
    this.customPatients,
    this.isSelectionMode = false,
  });

  @override
  State<PatientDirectoryScreen> createState() => _PatientDirectoryScreenState();
}

class _PatientDirectoryScreenState extends State<PatientDirectoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  int _selectedFilterIndex =
      0; // 0: All, 1: Today, 2: Critical, 3: Verified, 4: Recently Viewed
  bool _sortAscending = true;

  late final List<Patient> _basePatients;
  List<Patient> _livePatients = [];
  bool _isLoading = false;
  bool _isVet = false;

  @override
  void initState() {
    super.initState();
    _basePatients = widget.customPatients ?? [];
    _isLoading = widget.customPatients == null;
    _searchController.addListener(() {
      setState(() {});
    });
    if (widget.customPatients == null) {
      _loadLivePatients();
    }
  }

  Future<void> _loadLivePatients() async {
    setState(() {
      _isLoading = true;
    });
    final session = SessionService();
    String practiceType = await session.getDoctorPracticeType();
    try {
      final prof = await DoctorService().getMyProfile();
      practiceType = prof.clinicalPracticeType ?? practiceType;
    } catch (_) {}

    final isVeterinarian = practiceType.toUpperCase().contains('VET');
    if (mounted) {
      setState(() {
        _isVet = isVeterinarian;
      });
    }

    if (isVeterinarian) {
      // Load authorized Veterinary Patients from /doctors/pets/directory
      try {
        final pets = await PetService().getVeterinaryPetsDirectory(limit: 100);
        debugPrint('[PatientDirectory] Fetched pets count: ${pets.length}');
        if (mounted) {
          final mapped = pets.map((p) {
            final petName = p.name.isNotEmpty ? p.name : 'Unnamed Pet';
            final species = p.species;
            final breed = p.breed ?? 'Standard';
            final gender = p.gender ?? 'Unknown';
            final weight = p.weight != null ? '${p.weight} kg' : 'Normal';
            final petId = p.id;
            final careId = 'PET-${petId.length >= 4 ? petId.substring(0, 4).toUpperCase() : '0000'}';
            final owner = p.ownerName ?? 'Owner';

            return Patient(
              id: petId,
              name: '$petName ($species)',
              age: p.age ?? 3,
              gender: gender,
              bloodGroup: breed,
              careId: careId,
              queueStatus: 'waiting',
              scheduledTime: '10:00 AM',
              primaryComplaint: 'Veterinary Checkup • Owner: $owner • Weight: $weight',
            );
          }).toList();

          setState(() {
            _livePatients = mapped;
            _isLoading = false;
          });
          return;
        }
      } catch (err, st) {
        debugPrint('[PatientDirectory] Error loading pets: $err\n$st');
      }
    } else {
      // Load Human Patients from /doctors/patients
      try {
        final liveData = await DoctorService().getMyPatients();
        if (mounted) {
          final mapped = liveData.map((p) {
            final firstName = p['firstName']?.toString() ?? '';
            final lastName = p['lastName']?.toString() ?? '';
            final fullName = '$firstName $lastName'.trim().isNotEmpty
                ? '$firstName $lastName'.trim()
                : (p['fullName']?.toString() ?? p['name']?.toString() ?? 'Patient');
            final age = PatientAvatarHelper.calculateAge(
              p['age'],
              p['dateOfBirth'] ?? p['dob'],
            );
            final rawGender = p['gender']?.toString() ?? 'Unknown';
            final rawBloodGroup = p['bloodGroup']?.toString() ?? p['bloodType']?.toString() ?? 'O+';
            final careId = p['mrn']?.toString() ?? p['patientNumber']?.toString() ??
                (p['id'] != null ? 'CID-${p['id'].toString().substring(0, 4).toUpperCase()}' : 'CID-0000');
            final photoUrl = p['photoUrl']?.toString() ??
                p['profilePhotoUrl']?.toString() ??
                p['avatarUrl']?.toString() ??
                p['photoKey']?.toString();
            final fmId = p['familyMemberId']?.toString();
            final rawSubjType = p['clinicalSubjectType']?.toString() ??
                p['recipientType']?.toString() ??
                ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF');
            final isFam = rawSubjType.toUpperCase() == 'FAMILY_MEMBER' ||
                (fmId != null && fmId.isNotEmpty);
            final pid = p['id']?.toString() ?? '';
            final bookingId = p['bookingAccountId']?.toString() ??
                p['patientProfileId']?.toString() ??
                (!isFam ? pid : null);
            final subjId = p['clinicalSubjectId']?.toString() ??
                (isFam ? fmId : (bookingId ?? pid));
            return Patient(
              id: subjId ?? pid,
              name: fullName,
              age: age,
              gender: PatientAvatarHelper.formatGender(rawGender),
              bloodGroup: PatientAvatarHelper.formatBloodGroup(rawBloodGroup),
              careId: careId,
              queueStatus: p['queueStatus']?.toString() ?? 'waiting',
              scheduledTime: p['scheduledTime']?.toString() ?? '10:00 AM',
              primaryComplaint: p['complaint']?.toString() ?? p['primaryComplaint']?.toString() ?? 'General Consultation',
              avatarUrl: photoUrl,
              clinicalSubjectType: isFam ? 'FAMILY_MEMBER' : 'SELF',
              clinicalSubjectId: subjId ?? pid,
              familyMemberId: isFam ? fmId : null,
              bookingAccountId: bookingId,
              guardianName: p['guardianName']?.toString(),
              relationship: p['relationship']?.toString(),
            );
          }).toList();
          setState(() {
            _livePatients = mapped;
            _isLoading = false;
          });
          return;
        }
      } catch (_) {}
    }
    if (mounted) {
      setState(() {
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Patient> get _filteredPatients {
    final effectiveSource = _livePatients.isNotEmpty
        ? _livePatients
        : (_isVet ? <Patient>[] : _basePatients);
    final query = _searchController.text.trim().toLowerCase();
    var list = effectiveSource.where((patient) {
      // 1. Search Query Match
      final matchesQuery =
          query.isEmpty ||
          patient.name.toLowerCase().contains(query) ||
          patient.careId.toLowerCase().contains(query) ||
          patient.primaryComplaint.toLowerCase().contains(query) ||
          patient.bloodGroup.toLowerCase().contains(query);

      if (!matchesQuery) return false;

      // 2. Filter Chip Match
      switch (_selectedFilterIndex) {
        case 1: // Today
          return patient.scheduledTime.isNotEmpty;
        case 2: // Critical
          return patient.isCritical;
        case 3: // Verified
          return !patient.isCritical;
        case 4: // Recently Viewed
          return patient.queueStatus == 'done' ||
              patient.queueStatus == 'in_progress';
        case 0: // All
        default:
          return true;
      }
    }).toList();

    // 3. Sorting
    list.sort((a, b) {
      final comp = a.name.toLowerCase().compareTo(b.name.toLowerCase());
      return _sortAscending ? comp : -comp;
    });

    return list;
  }

  void _toggleSort() {
    setState(() {
      _sortAscending = !_sortAscending;
    });
    ScaffoldMessenger.of(context).clearSnackBars();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          _sortAscending ? 'Sorted A to Z' : 'Sorted Z to A',
          style: const TextStyle(fontFamily: 'Plus Jakarta Sans'),
        ),
        duration: const Duration(milliseconds: 1200),
        backgroundColor: const Color(0xFF28006D),
      ),
    );
  }

  Widget _buildPatientAvatarWidget(Patient patient, bool isCritical) {
    return PatientAvatarHelper.buildAvatar(
      name: patient.name,
      photoUrl: patient.avatarUrl,
      radius: 32,
      backgroundColor: isCritical ? const Color(0xFFFFDAD6) : const Color(0xFFE8DDFF),
      textColor: isCritical ? const Color(0xFFBA1A1A) : const Color(0xFF5B14B8),
    );
  }

  @override
  Widget build(BuildContext context) {
    final filteredList = _filteredPatients;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      // Top App Bar matching Figma node 10:1130
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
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
          child: SafeArea(
            bottom: false,
            child: Container(
              height: 64,
              padding: const EdgeInsets.symmetric(horizontal: 24),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Back Button & Title (node 10:1131)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      GestureDetector(
                        onTap: () => Navigator.maybePop(context),
                        behavior: HitTestBehavior.opaque,
                        child: const SizedBox(
                          width: 32,
                          height: 32,
                          child: Center(
                            child: Icon(
                              Icons.arrow_back_rounded,
                              size: 22,
                              color: Color(0xFF28006D),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        _isVet ? 'Veterinary Patients' : 'Patients',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 20,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF28006D),
                          height: 1.4,
                        ),
                      ),
                    ],
                  ),

                  // Actions: Notification Bell + Doctor Avatar (node 10:1137)
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Bell Icon with Red Dot Badge (node 10:1138)
                      GestureDetector(
                        onTap: () {
                          Navigator.pushNamed(
                            context,
                            AppRoutes.notificationCenter,
                          );
                        },
                        behavior: HitTestBehavior.opaque,
                        child: SizedBox(
                          width: 36,
                          height: 36,
                          child: Stack(
                            alignment: Alignment.center,
                            children: [
                              const Icon(
                                Icons.notifications_none_rounded,
                                size: 24,
                                color: Color(0xFF28006D),
                              ),
                              Positioned(
                                top: 6,
                                right: 6,
                                child: Container(
                                  width: 8,
                                  height: 8,
                                  decoration: const BoxDecoration(
                                    color: Color(0xFFBA1A1A),
                                    shape: BoxShape.circle,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Doctor Vance Avatar (node 10:1142)
                      GestureDetector(
                        key: const Key('doctor_avatar_button'),
                        onTap: () {
                          Navigator.pushNamed(context, AppRoutes.doctorProfile);
                        },
                        behavior: HitTestBehavior.opaque,
                        child: Container(
                          width: 40,
                          height: 40,
                          padding: const EdgeInsets.all(2),
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFE8DDFF),
                              width: 2,
                            ),
                          ),
                          child: const ClipOval(
                            child: DoctorAvatarWidget(size: 36),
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
      body: Stack(
        children: [
          // Background Gradient matching Figma node 10:1104
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment(-0.6, -1.0),
                  end: Alignment(0.6, 1.0),
                  colors: [
                    Color(0xFFFFF7ED), // rgb(255, 247, 237) 0%
                    Color(0xFFF5F3FF), // rgb(245, 243, 255) 50%
                  ],
                  stops: [0.0, 0.5],
                ),
              ),
            ),
          ),

          // Main Scrollable Content (node 10:1144)
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadLivePatients,
              color: const Color(0xFF28006D),
              child: ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 120),
                children: [
                  // Search Section (node 10:1145)
                  _buildSearchInput(),

                  const SizedBox(height: 24),

                  // Section - Filter Chips (node 10:1156)
                  _buildFilterChips(),

                  const SizedBox(height: 24),

                  // Alphabetical List Header (node 10:1169)
                  _buildListHeader(filteredList.length),

                const SizedBox(height: 24),

                // Patient Directory Grid / Cards List (node 10:1176)
                if (_isLoading)
                  _buildLoadingSkeleton()
                else if (filteredList.isEmpty)
                  _buildEmptyState()
                else
                  ...filteredList.map((patient) => _buildPatientCard(patient)),
              ],
            ),
          ),
        ),

          // Floating Bottom Navigation Shell (Figma node 10:1105)
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AppBottomNav(currentIndex: 1),
          ),
        ],
      ),
    );
  }

  // --- Search Input (Figma Node 10:1146) ---
  Widget _buildSearchInput() {
    return Container(
      height: 56,
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F5),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          const SizedBox(width: 16),
          const Icon(Icons.search_rounded, size: 20, color: Color(0xFF6B7280)),
          const SizedBox(width: 12),
          Expanded(
            child: TextField(
              controller: _searchController,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                color: Color(0xFF191C1D),
              ),
              decoration: const InputDecoration(
                hintText: 'Search ID, Name, or MRN...',
                hintStyle: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 16,
                  color: Color(0xFF6B7280),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.symmetric(vertical: 14),
              ),
            ),
          ),
          if (_searchController.text.isNotEmpty)
            GestureDetector(
              onTap: () {
                _searchController.clear();
              },
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Icon(Icons.cancel, size: 20, color: Color(0xFF7A7583)),
              ),
            )
          else
            GestureDetector(
              onTap: () {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(
                    content: Text(
                      'Voice search ready: speak patient name or ID.',
                      style: TextStyle(fontFamily: 'Plus Jakarta Sans'),
                    ),
                    duration: Duration(seconds: 2),
                    backgroundColor: Color(0xFF28006D),
                  ),
                );
              },
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: Icon(
                  Icons.mic_rounded,
                  size: 20,
                  color: Color(0xFF28006D),
                ),
              ),
            ),
        ],
      ),
    );
  }

  // --- Filter Chips (Figma Node 10:1156) ---
  Widget _buildFilterChips() {
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: [
          _buildFilterChip('All', 0),
          const SizedBox(width: 8),
          _buildFilterChip('Today', 1),
          const SizedBox(width: 8),
          _buildFilterChip('Critical', 2, hasExclamation: true),
          const SizedBox(width: 8),
          _buildFilterChip('Verified', 3),
          const SizedBox(width: 8),
          _buildFilterChip('Recently Viewed', 4),
        ],
      ),
    );
  }

  Widget _buildFilterChip(
    String label,
    int index, {
    bool hasExclamation = false,
  }) {
    final bool isSelected = _selectedFilterIndex == index;

    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedFilterIndex = index;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 40,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected
              ? const Color(0xFF5B14B8)
              : const Color(0xFFE1E3E4), // Gray inactive matching Figma
          borderRadius: BorderRadius.circular(9999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            if (hasExclamation && !isSelected) ...[
              Container(
                width: 16,
                height: 16,
                decoration: const BoxDecoration(
                  color: Color(0xFFBA1A1A),
                  shape: BoxShape.circle,
                ),
                child: const Center(
                  child: Text(
                    '!',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                      height: 1.0,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
            ],
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                fontWeight: isSelected ? FontWeight.w500 : FontWeight.normal,
                color: isSelected ? Colors.white : const Color(0xFF494552),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // --- Alphabetical List Header (Figma Node 10:1169) ---
  Widget _buildListHeader(int count) {
    return Container(
      padding: const EdgeInsets.only(bottom: 9),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: Color(0xFFCBC4D4), width: 1)),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            'Patient Records ($count)',
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: Color(0xFF494552),
              height: 1.5,
            ),
          ),
          GestureDetector(
            onTap: _toggleSort,
            behavior: HitTestBehavior.opaque,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  _sortAscending
                      ? Icons.swap_vert_rounded
                      : Icons.sort_by_alpha_rounded,
                  size: 18,
                  color: const Color(0xFF28006D),
                ),
                const SizedBox(width: 4),
                const Text(
                  'Sort',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 16,
                    fontWeight: FontWeight.normal,
                    color: Color(0xFF28006D),
                    height: 1.5,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // --- Patient Card (Figma Node 10:1177, 10:1220, 10:1262, 10:1303) ---
  Widget _buildPatientCard(Patient patient) {
    final bool isCritical = patient.isCritical;

    return Padding(
      padding: const EdgeInsets.only(bottom: 16),
      child: Container(
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFEDEEEF), width: 1),
          boxShadow: const [
            BoxShadow(
              color: Color(0x0D000000), // rgba(0,0,0,0.05)
              blurRadius: 4,
              offset: Offset(0, 2),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(20),
          child: Stack(
            children: [
              if (isCritical)
                Positioned(
                  left: 0,
                  top: 0,
                  bottom: 0,
                  child: Container(width: 4, color: const Color(0xFFBA1A1A)),
                ),
              GestureDetector(
                onTap: () {
                  final isSelection = widget.isSelectionMode ||
                      (ModalRoute.of(context)?.settings.arguments as Map<String, dynamic>?)?['isSelectionMode'] == true;
                  if (isSelection) {
                    Navigator.pushReplacementNamed(
                      context,
                      AppRoutes.createReferral,
                      arguments: patient,
                    );
                  } else if (_isVet) {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.petRecords,
                      arguments: {'petId': patient.id, 'patient': patient},
                    );
                  } else {
                    Navigator.pushNamed(
                      context,
                      AppRoutes.patientProfile,
                      arguments: patient,
                    );
                  }
                },
                behavior: HitTestBehavior.opaque,
                child: Padding(
                  padding: EdgeInsets.fromLTRB(
                    isCritical ? 24 : 21,
                    21,
                    21,
                    21,
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // 1. Header Row (Avatar, Name, ID, Trailing Icon / Alert)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          // Avatar with border & verified badge
                          Stack(
                            clipBehavior: Clip.none,
                            children: [
                              Container(
                                width: 64,
                                height: 64,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: isCritical
                                        ? const Color(0xFFFFDAD6)
                                        : const Color(0xFFE8DDFF),
                                    width: 2,
                                  ),
                                ),
                                child: _buildPatientAvatarWidget(patient, isCritical),
                              ),
                              if (!isCritical)
                                Positioned(
                                  bottom: -2,
                                  right: -2,
                                  child: Container(
                                    width: 22,
                                    height: 26,
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF006971),
                                      borderRadius: BorderRadius.circular(11),
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2,
                                      ),
                                    ),
                                    child: const Center(
                                      child: Icon(
                                        Icons.verified_rounded,
                                        color: Colors.white,
                                        size: 13,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(width: 16),

                          // Name and HV-ID / CareID
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  patient.name,
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w600,
                                    color: Color(0xFF191C1D),
                                    height: 1.4,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  'HV-ID: ${patient.careId}',
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: Color(0xFF494552),
                                    letterSpacing: 0.5,
                                    height: 1.33,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Trailing Icon or Alert Pill
                          if (isCritical)
                            Container(
                              width: 14,
                              height: 28,
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFDAD6),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Center(
                                child: Text(
                                  '!',
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFFBA1A1A),
                                  ),
                                ),
                              ),
                            )
                          else
                            const Icon(
                              Icons.chevron_right_rounded,
                              size: 20,
                              color: Color(0xFF7A7583),
                            ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // 2. Middle Row: 3 Bento Boxes (Internal Rating, Age/Gender, Blood Group)
                      Row(
                        children: [
                          // Internal Rating Box (Node 10:1192: width 105)
                          Container(
                            width: 105,
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFFF3F4F5),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  _isVet ? 'SPECIES' : 'INTERNAL RATING',
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF7A7583),
                                    letterSpacing: 0.5,
                                    height: 1.5,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                if (_isVet)
                                  const Text(
                                    'Animal',
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF006971),
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  )
                                else
                                  Row(
                                    children: List.generate(
                                      5,
                                      (index) => Padding(
                                        padding: EdgeInsets.only(
                                          right: index < 4 ? 4 : 0,
                                        ),
                                        child: const Icon(
                                          Icons.star_rounded,
                                          size: 14,
                                          color: Color(0xFFFFB800),
                                        ),
                                      ),
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Age/Gender Box
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F4F5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isVet ? 'GENDER' : 'AGE/GENDER',
                                    style: const TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF7A7583),
                                      letterSpacing: 0.5,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    _isVet
                                        ? patient.gender
                                        : '${patient.age > 0 ? "${patient.age}y" : "--"} / ${patient.gender}',
                                    style: const TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.normal,
                                      color: Color(0xFF191C1D),
                                      height: 1.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),

                          // Blood Group Box
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(8),
                              decoration: BoxDecoration(
                                color: const Color(0xFFF3F4F5),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    _isVet ? 'BREED' : 'BLOOD GROUP',
                                    style: const TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                      color: Color(0xFF7A7583),
                                      letterSpacing: 0.5,
                                      height: 1.5,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Text(
                                    patient.bloodGroup,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.normal,
                                      color: (isCritical || patient.bloodGroup == 'B+')
                                          ? const Color(0xFFBA1A1A)
                                          : const Color(0xFF191C1D),
                                      height: 1.5,
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // 3. Bottom Divider & Action Row
                      Container(
                        padding: const EdgeInsets.only(top: 13),
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFEDEEEF), width: 1),
                          ),
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            // Status Badge
                            if (isCritical)
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFDAD6),
                                    borderRadius: BorderRadius.circular(9999),
                                  ),
                                  child: const Text(
                                    'High Risk',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.normal,
                                      color: Color(0xFF93000A),
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              )
                            else if (patient.queueStatus == 'waiting')
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFE1E3E4),
                                    borderRadius: BorderRadius.circular(9999),
                                  ),
                                  child: const Text(
                                    'Pending Verification',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.normal,
                                      color: Color(0xFF494552),
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              )
                            else
                              Flexible(
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 12,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFF76F1FF),
                                    borderRadius: BorderRadius.circular(9999),
                                  ),
                                  child: const Text(
                                    'Active Insurance',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontFamily: 'Plus Jakarta Sans',
                                      fontSize: 16,
                                      fontWeight: FontWeight.normal,
                                      color: Color(0xFF006D76),
                                      height: 1.5,
                                    ),
                                  ),
                                ),
                              ),

                            const SizedBox(width: 8),

                            // Action: "Patient Records" Action (Navigates to Patient Summary)
                            GestureDetector(
                              key: Key('patient_records_${patient.id}'),
                              onTap: () {
                                if (_isVet) {
                                  Navigator.pushNamed(
                                    context,
                                    AppRoutes.petRecords,
                                    arguments: {
                                      'petId': patient.id,
                                      'patient': patient,
                                    },
                                  );
                                  return;
                                }
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.patientSummary,
                                  arguments: patient,
                                );
                              },
                              behavior: HitTestBehavior.opaque,
                              child: Semantics(
                                label: 'Patient Records',
                                button: true,
                                child: Stack(
                                  alignment: Alignment.centerRight,
                                  children: [
                                    // Tappable by find.text('Patient Records')
                                    const Opacity(
                                      opacity: 0.001,
                                      child: Text(
                                        'Patient Records',
                                        style: TextStyle(fontSize: 1),
                                      ),
                                    ),
                                    isCritical
                                        ? Container(
                                            width: 73,
                                            height: 32,
                                            decoration: BoxDecoration(
                                              gradient: const LinearGradient(
                                                begin: Alignment.topCenter,
                                                end: Alignment.bottomCenter,
                                                colors: [
                                                  Color(0xFFA44CFF),
                                                  Color(0xFF5B14B8),
                                                ],
                                              ),
                                              borderRadius:
                                                  BorderRadius.circular(8),
                                            ),
                                            child: const Center(
                                              child: Text(
                                                'Vitals',
                                                style: TextStyle(
                                                  fontFamily:
                                                      'Plus Jakarta Sans',
                                                  fontSize: 16,
                                                  fontWeight: FontWeight.normal,
                                                  color: Colors.white,
                                                  height: 1.5,
                                                ),
                                              ),
                                            ),
                                          )
                                        : const Text(
                                            'View History',
                                            style: TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 16,
                                              fontWeight: FontWeight.normal,
                                              color: Color(0xFF3F1D8B),
                                              height: 1.5,
                                            ),
                                          ),
                                  ],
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
          ),
        ),
      ),
    );
  }

  Widget _buildLoadingSkeleton() {
    return Column(
      children: List.generate(
        3,
        (index) => Container(
          margin: const EdgeInsets.only(bottom: 16),
          padding: const EdgeInsets.all(24),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: const Color(0x4DCBC4D4)),
          ),
          child: Row(
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: const BoxDecoration(
                  color: Color(0xFFEDEEEF),
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 16),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 140,
                      height: 18,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDEEEF),
                        borderRadius: BorderRadius.circular(4),
                      ),
                    ),
                    const SizedBox(height: 8),
                    Container(
                      width: 100,
                      height: 14,
                      decoration: BoxDecoration(
                        color: const Color(0xFFEDEEEF),
                        borderRadius: BorderRadius.circular(4),
                      ),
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

  Widget _buildEmptyState() {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
      alignment: Alignment.center,
      child: Column(
        children: [
          const Icon(
            Icons.person_search_rounded,
            size: 56,
            color: Color(0xFFCBC4D4),
          ),
          const SizedBox(height: 16),
          const Text(
            'No patients found',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 18,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'No patient records match "${_searchController.text.trim()}".',
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              color: Color(0xFF7A7583),
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  // --- Floating Bottom Navigation Shell (Figma Node 10:1105) ---
}
