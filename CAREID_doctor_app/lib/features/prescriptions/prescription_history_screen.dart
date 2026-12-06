import 'package:flutter/material.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/clinical_subject_selector.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';

class PrescriptionHistoryModel {
  final String id;
  final String prescriptionId;
  final String? patientProfileId;
  final String? familyMemberId;
  final String? recipientType;
  final String? clinicalSubjectName;
  final List<Map<String, dynamic>>? rawItems;
  final String medicationName;
  final String date;
  final String status; // 'Active', 'Completed', 'Cancelled'
  final String sig;
  final String prescriber;
  final bool hasRepeat;
  final double opacity;

  const PrescriptionHistoryModel({
    required this.id,
    this.prescriptionId = '',
    this.patientProfileId,
    this.familyMemberId,
    this.recipientType,
    this.clinicalSubjectName,
    this.rawItems,
    required this.medicationName,
    required this.date,
    required this.status,
    required this.sig,
    required this.prescriber,
    this.hasRepeat = false,
    this.opacity = 1.0,
  });
}

class PrescriptionHistoryScreen extends StatefulWidget {
  final List<PrescriptionHistoryModel>? customRecords;

  const PrescriptionHistoryScreen({super.key, this.customRecords});

  @override
  State<PrescriptionHistoryScreen> createState() =>
      _PrescriptionHistoryScreenState();
}

class _PrescriptionHistoryScreenState extends State<PrescriptionHistoryScreen> {
  final TextEditingController _searchController = TextEditingController();
  String _selectedFilter = 'Active';
  String _searchQuery = '';

  late List<PrescriptionHistoryModel> _allRecords;
  bool _isLoading = false;
  String? _errorMessage;
  String? _loadedSubjectKey;
  bool _hasLoadedOnce = false;

  Patient? _patient;
  String? _bookingAccountId;
  String? _familyMemberId;
  String _recipientType = 'SELF';
  String? _clinicalSubjectId;
  int _prescriptionLoadGeneration = 0;
  ClinicalSubject? _selectedSubject;
  List<ClinicalSubject> _availableSubjects = [];

  @override
  void initState() {
    super.initState();
    _allRecords = widget.customRecords ?? [];
    _searchController.addListener(() {
      setState(() {
        _searchQuery = _searchController.text.trim().toLowerCase();
      });
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.customRecords != null) return;
    _resolveSubjectFromArgs();
    final subjectKey = '$_recipientType:${_bookingAccountId ?? ''}:${_familyMemberId ?? 'SELF'}';
    if (!_hasLoadedOnce || _loadedSubjectKey != subjectKey) {
      _hasLoadedOnce = true;
      _loadedSubjectKey = subjectKey;
      _allRecords = [];
      _loadLivePrescriptions();
      _loadHouseholdSubjectsIfNeeded();
    }
  }

  void _resolveSubjectFromArgs() {
    final arg = ModalRoute.of(context)?.settings.arguments;
    if (arg is Patient) {
      _patient = arg;
      _bookingAccountId = arg.resolvedBookingAccountId;
      _familyMemberId = (arg.familyMemberId != null && arg.familyMemberId!.isNotEmpty)
          ? arg.familyMemberId
          : null;
      _recipientType = arg.isFamilyMember ? 'FAMILY_MEMBER' : 'SELF';
      _clinicalSubjectId = arg.resolvedSubjectId;
      _selectedSubject = ClinicalSubject(
        subjectType: _recipientType,
        patientProfileId: _bookingAccountId ?? arg.id,
        familyMemberId: _familyMemberId,
        displayName: arg.name,
        bookingUserName: arg.guardianName,
        relationship: arg.relationship,
      );
    } else if (arg is Map) {
      final pat = arg['patient'] is Patient ? arg['patient'] as Patient : null;
      _patient = pat;
      final fmId = arg['familyMemberId']?.toString() ?? pat?.familyMemberId;
      final rawType = arg['recipientType']?.toString() ??
          arg['clinicalSubjectType']?.toString() ??
          pat?.clinicalSubjectType;
      final isFam = rawType?.toUpperCase() == 'FAMILY_MEMBER' ||
          (fmId != null && fmId.isNotEmpty);
      _familyMemberId = (fmId != null && fmId.isNotEmpty) ? fmId : null;
      _recipientType = isFam ? 'FAMILY_MEMBER' : 'SELF';
      _bookingAccountId = (arg['bookingAccountId'] ??
              arg['patientProfileId'] ??
              arg['patientId'] ??
              pat?.resolvedBookingAccountId ??
              (!isFam ? arg['id'] : null))
          ?.toString();
      _clinicalSubjectId = (arg['clinicalSubjectId'] ??
              (isFam ? _familyMemberId : _bookingAccountId) ??
              pat?.resolvedSubjectId)
          ?.toString();
      final displayName = (arg['clinicalSubjectName'] ??
              arg['patientName'] ??
              pat?.name ??
              '')
          .toString()
          .trim();
      if (displayName.isNotEmpty || (_bookingAccountId ?? '').isNotEmpty || _familyMemberId != null) {
        _selectedSubject = ClinicalSubject(
          subjectType: _recipientType,
          patientProfileId: _bookingAccountId ?? '',
          familyMemberId: _familyMemberId,
          displayName: displayName.isNotEmpty ? displayName : 'Patient',
          bookingUserName: arg['guardianName']?.toString() ?? pat?.guardianName,
          relationship: arg['relationship']?.toString() ?? pat?.relationship,
        );
      }
    } else if (arg is String && arg.isNotEmpty) {
      _bookingAccountId = arg;
      _familyMemberId = null;
      _recipientType = 'SELF';
      _clinicalSubjectId = arg;
      _selectedSubject = ClinicalSubject(
        subjectType: 'SELF',
        patientProfileId: arg,
        displayName: 'Patient',
      );
    }
  }

  Future<void> _loadHouseholdSubjectsIfNeeded() async {
    final bookingId = _bookingAccountId;
    if (bookingId == null || bookingId.isEmpty) return;
    if (_availableSubjects.isNotEmpty) return;
    try {
      final profile = await DoctorService().getPatientById(bookingId);
      if (!mounted || profile.isEmpty) return;
      final selfName = (profile['fullName'] ??
              '${profile['firstName'] ?? ''} ${profile['lastName'] ?? ''}')
          .toString()
          .trim();
      final list = <ClinicalSubject>[
        ClinicalSubject(
          subjectType: 'SELF',
          patientProfileId: bookingId,
          displayName: selfName.isNotEmpty ? selfName : (_selectedSubject?.displayName ?? 'Self'),
        ),
      ];
      final members = profile['familyMembers'];
      if (members is List) {
        for (final m in members) {
          if (m is Map) {
            final fmId = m['id']?.toString() ?? '';
            if (fmId.isEmpty) continue;
            final fmName = (m['fullName'] ??
                    '${m['firstName'] ?? ''} ${m['lastName'] ?? ''}')
                .toString()
                .trim();
            list.add(
              ClinicalSubject(
                subjectType: 'FAMILY_MEMBER',
                patientProfileId: bookingId,
                familyMemberId: fmId,
                displayName: fmName.isNotEmpty ? fmName : 'Dependent',
                bookingUserName: selfName.isNotEmpty ? selfName : null,
                relationship: m['relationship']?.toString(),
              ),
            );
          }
        }
      }
      if (list.length > 1 && mounted) {
        setState(() {
          _availableSubjects = list;
        });
      }
    } catch (_) {}
  }

  void _onSubjectChanged(ClinicalSubject subject) {
    final nextFmId = subject.isFamilyMember ? subject.familyMemberId : null;
    final nextType = subject.normalizedSubjectType;
    final nextKey = '$nextType:${subject.patientProfileId}:${nextFmId ?? 'SELF'}';
    if (_loadedSubjectKey == nextKey) return;
    setState(() {
      _selectedSubject = subject;
      _bookingAccountId = subject.patientProfileId;
      _familyMemberId = nextFmId;
      _recipientType = nextType;
      _clinicalSubjectId = nextFmId ?? subject.patientProfileId;
      _loadedSubjectKey = nextKey;
      _allRecords = [];
      _patient = Patient(
        id: _clinicalSubjectId ?? subject.patientProfileId,
        name: subject.displayName,
        age: 0,
        gender: 'Not Specified',
        bloodGroup: '',
        careId: '',
        clinicalSubjectType: nextType,
        clinicalSubjectId: _clinicalSubjectId,
        familyMemberId: nextFmId,
        bookingAccountId: subject.patientProfileId,
        guardianName: subject.bookingUserName,
        relationship: subject.relationship,
      );
    });
    _loadLivePrescriptions();
  }

  Future<void> _loadLivePrescriptions() async {
    final generation = ++_prescriptionLoadGeneration;
    final bookingId = _bookingAccountId;
    final fmId = _familyMemberId;
    final recipientType = _recipientType;
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _allRecords = [];
      });
    }

    try {
      final List<Map<String, dynamic>> prescs = [];
      final docService = DoctorService();
      if (recipientType == 'FAMILY_MEMBER' && (fmId == null || fmId.isEmpty)) {
        throw StateError('Clinical family member identity unavailable');
      }
      if (fmId != null && fmId.isNotEmpty) {
        if (bookingId == null || bookingId.isEmpty || bookingId == fmId) {
          throw StateError('Booking account unavailable for selected family member');
        }
        final seenIds = <String>{};
        int page = 1;
        while (true) {
          final pageList = await docService.getPatientPrescriptions(
            bookingId,
            familyMemberId: fmId,
            recipientType: 'FAMILY_MEMBER',
            page: page,
            limit: 50,
          );
          if (pageList.isEmpty) break;
          for (final item in pageList) {
            final id = item['id']?.toString() ?? '';
            if (id.isEmpty || seenIds.add(id)) {
              prescs.add(item);
            }
          }
          if (pageList.length < 50 || page >= 20) break;
          page++;
        }
      } else if (bookingId != null && bookingId.isNotEmpty && !bookingId.startsWith('p-figma')) {
        final seenIds = <String>{};
        int page = 1;
        while (true) {
          final pageList = await docService.getPatientPrescriptions(
            bookingId,
            recipientType: 'SELF',
            page: page,
            limit: 50,
          );
          if (pageList.isEmpty) break;
          for (final item in pageList) {
            final id = item['id']?.toString() ?? '';
            if (id.isEmpty || seenIds.add(id)) {
              prescs.add(item);
            }
          }
          if (pageList.length < 50 || page >= 20) break;
          page++;
        }
      } else {
        final fallbackList = await PrescriptionService().getPrescriptions();
        prescs.addAll(fallbackList);
      }

      if (!mounted || generation != _prescriptionLoadGeneration) return;
      final List<PrescriptionHistoryModel> liveItems = [];
      for (final p in prescs) {
        if (bookingId != null && bookingId.isNotEmpty && (p['familyMemberId']?.toString() != fmId)) continue;
        final pid = p['id']?.toString() ?? '';
        final statusRaw = p['status']?.toString().toUpperCase() ?? '';
        final String status;
        if (statusRaw == 'COMPLETED' || statusRaw == 'DISPENSED' || statusRaw == 'COLLECTED') {
          status = 'Completed';
        } else if (statusRaw == 'CANCELLED' || statusRaw == 'DISCONTINUED') {
          status = 'Cancelled';
        } else if (statusRaw == 'DRAFT') {
          status = 'Draft — Unissued';
        } else if (statusRaw == 'ACTIVE' || statusRaw == 'VERIFIED') {
          status = 'Active';
        } else {
          status = 'Status not confirmed';
        }

        final prescriberObj = p['doctor'] as Map<String, dynamic>?;
        final prescriberName = p['prescribedBy']?.toString() ??
            p['doctorName']?.toString() ??
            (prescriberObj != null && prescriberObj['fullName'] != null
                ? prescriberObj['fullName'].toString()
                : (p['prescriber']?.toString() ?? 'Attending Physician'));
        final dateStr = p['reportDate']?.toString() ??
            p['prescribedAt']?.toString() ??
            p['createdAt']?.toString() ??
            'Recent';
        final date = dateStr.length >= 10 ? dateStr.substring(0, 10) : dateStr;
        final itemFmId = p['familyMemberId']?.toString();
        final itemRecipType = p['recipientType']?.toString() ??
            ((itemFmId != null && itemFmId.isNotEmpty) ? 'FAMILY_MEMBER' : recipientType);
        final itemSubjName = p['clinicalSubjectName']?.toString() ??
            p['patientName']?.toString() ??
            _selectedSubject?.displayName;

        final items = (p['medications'] as List?) ?? (p['items'] as List?);
        final rawItemsList = items
            ?.whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
        if (items != null && items.isNotEmpty) {
          for (final it in items) {
            if (it is Map<String, dynamic>) {
              final drug = it['drugName']?.toString() ?? it['name']?.toString() ?? 'Medication';
              final dosage = it['dosage']?.toString() ?? '';
              final freq = it['frequency']?.toString() ?? 'As directed';
              final duration = it['duration']?.toString() ??
                  (it['durationDays'] != null ? '${it['durationDays']} Days' : '');
              final instructions = it['instructions']?.toString() ?? '';
              final sigParts = [
                freq,
                if (duration.isNotEmpty) duration,
                if (instructions.isNotEmpty) instructions,
              ];
              liveItems.add(
                PrescriptionHistoryModel(
                  id: '$pid-${it['id'] ?? drug}',
                  prescriptionId: pid,
                  patientProfileId: p['patientProfileId']?.toString() ?? bookingId,
                  familyMemberId: itemFmId,
                  recipientType: itemRecipType,
                  clinicalSubjectName: itemSubjName,
                  rawItems: rawItemsList,
                  medicationName: '$drug $dosage'.trim(),
                  date: date,
                  status: status,
                  sig: sigParts.join(' • '),
                  prescriber: prescriberName,
                  hasRepeat: status == 'Active',
                  opacity: status == 'Active' ? 1.0 : 0.8,
                ),
              );
            }
          }
        } else {
          final medName = p['title']?.toString() ??
              p['diagnosisCode']?.toString() ??
              'Prescription';
          final sigText = p['description']?.toString() ??
              p['notes']?.toString() ??
              'Clinical prescription';
          liveItems.add(
            PrescriptionHistoryModel(
              id: pid,
              prescriptionId: pid,
              patientProfileId: p['patientProfileId']?.toString() ?? bookingId,
              familyMemberId: itemFmId,
              recipientType: itemRecipType,
              clinicalSubjectName: itemSubjName,
              rawItems: rawItemsList,
              medicationName: medName,
              date: date,
              status: status,
              sig: sigText,
              prescriber: prescriberName,
              hasRepeat: status == 'Active',
              opacity: status == 'Active' ? 1.0 : 0.8,
            ),
          );
        }
      }

      setState(() {
        _allRecords = liveItems;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted || generation != _prescriptionLoadGeneration) return;
      setState(() {
        _allRecords = [];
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

  List<PrescriptionHistoryModel> get _filteredRecords {
    return _allRecords.where((item) {
      bool matchesFilter;
      if (_selectedFilter == 'All') {
        matchesFilter = true;
      } else {
        matchesFilter =
            item.status.toLowerCase() == _selectedFilter.toLowerCase();
      }

      final matchesSearch =
          _searchQuery.isEmpty ||
          item.medicationName.toLowerCase().contains(_searchQuery) ||
          item.sig.toLowerCase().contains(_searchQuery) ||
          item.prescriber.toLowerCase().contains(_searchQuery);

      return matchesFilter && matchesSearch;
    }).toList();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FA),
      appBar: PreferredSize(
        preferredSize: const Size.fromHeight(64),
        child: Container(
          decoration: const BoxDecoration(
            color: Color(0xFFF8F9FA),
            boxShadow: [
              BoxShadow(
                color: Color.fromRGBO(0, 0, 0, 0.05),
                blurRadius: 1,
                offset: Offset(0, 1),
              ),
            ],
          ),
          child: SafeArea(
            bottom: false,
            child: SizedBox(
              height: 64,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Row(
                  children: [
                    IconButton(
                      icon: const Icon(
                        Icons.arrow_back,
                        color: Color(0xFF28006D),
                        size: 22,
                      ),
                      splashRadius: 24,
                      onPressed: () {
                        if (Navigator.canPop(context)) {
                          Navigator.pop(context);
                        } else {
                          Navigator.pushReplacementNamed(
                            context,
                            AppRoutes.dashboard,
                          );
                        }
                      },
                    ),
                    Expanded(
                      child: Center(
                        child: Text(
                          'Prescription History',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF28006D),
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(
                        Icons.notifications_none_outlined,
                        color: Color(0xFF28006D),
                        size: 22,
                      ),
                      splashRadius: 24,
                      onPressed: () {
                        Navigator.pushNamed(context, AppRoutes.notificationCenter);
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: Stack(
        children: [
          // Background Gradient matching Figma node 10:4820
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment(-0.35, -0.94),
                end: Alignment(0.35, 0.94),
                colors: [Color(0xFFFFF7ED), Color(0xFFF5F3FF)],
              ),
            ),
            child: SafeArea(
              top: false,
              bottom: false,
              child: RefreshIndicator(
                onRefresh: _loadLivePrescriptions,
                child: ListView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(24, 20, 24, 120),
                  children: [
                    if (_selectedSubject != null || _availableSubjects.isNotEmpty) ...[
                      ClinicalSubjectSelector(
                        selected: _selectedSubject,
                        subjects: _availableSubjects,
                        onChanged: _onSubjectChanged,
                      ),
                      const SizedBox(height: 16),
                    ],
                    // Section - Search & Filter (Figma Node 10:4822)
                    _buildSearchAndFilterSection(),

                    const SizedBox(height: 28),

                    // Section - Timeline / History List (Figma Node 10:4836)
                    _buildTimelineHistorySection(),
                  ],
                ),
              ),
            ),
          ),

          // Floating Bottom Navigation Shell (Figma Node 10:4898)
          _buildBottomNavigationShell(context),
        ],
      ),
    );
  }

  Widget _buildSearchAndFilterSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Search Input Bar (Figma Node 10:4823)
        Container(
          height: 49,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFF7A7583), width: 1),
          ),
          child: Row(
            children: [
              const SizedBox(width: 16),
              const Icon(Icons.search, size: 20, color: Color(0xFF6B7280)),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  controller: _searchController,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    color: const Color(0xFF191C1D),
                  ),
                  decoration: InputDecoration(
                    hintText: 'Search medications...',
                    hintStyle: GoogleFonts.plusJakartaSans(
                      fontSize: 16,
                      color: const Color(0xFF6B7280),
                    ),
                    border: InputBorder.none,
                    isDense: true,
                    contentPadding: EdgeInsets.zero,
                  ),
                ),
              ),
              if (_searchQuery.isNotEmpty)
                IconButton(
                  icon: const Icon(
                    Icons.clear,
                    size: 18,
                    color: Color(0xFF7A7583),
                  ),
                  splashRadius: 18,
                  onPressed: () {
                    _searchController.clear();
                  },
                ),
              const SizedBox(width: 12),
            ],
          ),
        ),

        const SizedBox(height: 16),

        // Filter Pills Row (Figma Node 10:4829)
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _buildFilterPill('Active'),
              _buildFilterPill('Draft — Unissued'),
              const SizedBox(width: 8),
              _buildFilterPill('Completed'),
              const SizedBox(width: 8),
              _buildFilterPill('Cancelled'),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFilterPill(String filterName) {
    final isSelected = _selectedFilter == filterName;
    return GestureDetector(
      onTap: () {
        setState(() {
          _selectedFilter = isSelected ? 'All' : filterName;
        });
      },
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 9),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFF006971) : Colors.white,
          borderRadius: BorderRadius.circular(9999),
          border: Border.all(
            color: isSelected
                ? const Color(0xFF006971)
                : const Color(0xFF7A7583),
            width: 1,
          ),
        ),
        child: Text(
          filterName,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 16,
            fontWeight: FontWeight.normal,
            color: isSelected ? Colors.white : const Color(0xFF494552),
          ),
        ),
      ),
    );
  }

  Widget _buildTimelineHistorySection() {
    if (_isLoading) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 48),
        child: Center(child: CircularProgressIndicator()),
      );
    }

    if (_errorMessage != null) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 36, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFCA5A5), width: 1),
        ),
        child: Column(
          children: [
            const Icon(Icons.error_outline_rounded, size: 40, color: Color(0xFFDC2626)),
            const SizedBox(height: 12),
            Text(
              'Unable to load prescription history',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF191C1D),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _errorMessage!,
              textAlign: TextAlign.center,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                color: const Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 14),
            ElevatedButton(
              onPressed: _loadLivePrescriptions,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    final records = _filteredRecords;

    if (records.isEmpty) {
      return Container(
        padding: const EdgeInsets.symmetric(vertical: 48, horizontal: 24),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        ),
        child: Center(
          child: Column(
            children: [
              const Icon(
                Icons.medication_outlined,
                size: 48,
                color: Color(0xFF7A7583),
              ),
              const SizedBox(height: 12),
              Text(
                'No prescriptions found.',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  color: const Color(0xFF191C1D),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                _allRecords.isEmpty
                    ? 'No prescriptions have been recorded for this patient.'
                    : 'Try adjusting your search or filter options',
                textAlign: TextAlign.center,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  color: const Color(0xFF494552),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Column(
      children: List.generate(records.length, (index) {
        final record = records[index];
        final isLast = index == records.length - 1;
        return _buildTimelineItem(record: record, isLast: isLast);
      }),
    );
  }

  Widget _buildTimelineItem({
    required PrescriptionHistoryModel record,
    required bool isLast,
  }) {
    final isActive = record.status.toLowerCase() == 'active';

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Left Timeline Track & Dot Column (Figma Node 10:4861 & 10:4885)
          SizedBox(
            width: 48,
            child: Stack(
              alignment: Alignment.topCenter,
              children: [
                // Connecting vertical timeline track
                if (!isLast)
                  Positioned(
                    top: 24,
                    bottom: -24,
                    left: 23,
                    child: Container(width: 2, color: const Color(0xFFE1E3E4)),
                  ),

                // 48x48 Circular Timeline Dot (Node 10:4862 / 10:4886)
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: isActive
                        ? const Color(0xFF3F1D8B)
                        : const Color(0xFFE1E3E4),
                    shape: BoxShape.circle,
                    border: Border.all(
                      color: const Color(0xFFF8F9FA),
                      width: 4,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color.fromRGBO(0, 0, 0, 0.05),
                        blurRadius: 1,
                        offset: Offset(0, 1),
                      ),
                    ],
                  ),
                  child: Center(
                    child: CustomPaint(
                      size: const Size(14, 18),
                      painter: MedicineJarPainter(
                        color: isActive
                            ? const Color(0xFFAB8EFD)
                            : const Color(0xFF494552),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(width: 16),

          // Right Prescription Card (Figma Node 10:4838 & 10:4866)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.only(bottom: 24),
              child: Opacity(
                opacity: record.opacity,
                child: Container(
                  padding: const EdgeInsets.all(21),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(20),
                    border: Border.all(
                      color: const Color(0xFFE1E3E4),
                      width: 1,
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color.fromRGBO(0, 0, 0, 0.05),
                        blurRadius: 4,
                        offset: Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Header: Medication Name + Date + Status Pill
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  record.medicationName,
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 20,
                                    fontWeight: FontWeight.w600,
                                    color: const Color(0xFF191C1D),
                                    height: 1.3,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Row(
                                  children: [
                                    const Icon(
                                      Icons.calendar_today_outlined,
                                      size: 13,
                                      color: Color(0xFF494552),
                                    ),
                                    const SizedBox(width: 5),
                                    Text(
                                      record.date,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 14,
                                        fontWeight: FontWeight.normal,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(width: 8),

                          // Status Badge (Node 10:4847 / 10:4875)
                          _buildStatusPill(record.status),
                        ],
                      ),

                      const SizedBox(height: 16),

                      // Inner Gray Background Container (Node 10:4849 / 10:4877)
                      Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF3F4F5),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text.rich(
                              TextSpan(
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: const Color(0xFF494552),
                                  height: 1.45,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'Sig: ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(
                                    text: record.sig,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text.rich(
                              TextSpan(
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 14,
                                  color: const Color(0xFF494552),
                                  height: 1.45,
                                ),
                                children: [
                                  const TextSpan(
                                    text: 'Prescriber: ',
                                    style: TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                  TextSpan(
                                    text: record.prescriber,
                                    style: const TextStyle(
                                      fontWeight: FontWeight.normal,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      const SizedBox(height: 16),

                      // Divider (Node 10:4854 / 10:4882)
                      const Divider(
                        height: 1,
                        thickness: 1,
                        color: Color(0xFFCBC4D4),
                      ),

                      const SizedBox(height: 14),

                      // Action Buttons Row (Node 10:4855 & 10:4859)
                      Row(
                        mainAxisAlignment: record.hasRepeat
                            ? MainAxisAlignment.spaceBetween
                            : MainAxisAlignment.end,
                        children: [
                          // View Details Button
                          GestureDetector(
                            onTap: () {
                              Navigator.pushNamed(
                                context,
                                AppRoutes.prescriptionPreview,
                                arguments: {
                                  'prescriptionId': record.prescriptionId.isNotEmpty
                                      ? record.prescriptionId
                                      : record.id,
                                  'patientProfileId': record.patientProfileId ?? _bookingAccountId,
                                  if ((record.familyMemberId ?? _familyMemberId) != null)
                                    'familyMemberId': record.familyMemberId ?? _familyMemberId,
                                  'recipientType': record.recipientType ?? _recipientType,
                                },
                              );
                            },
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                vertical: 8,
                                horizontal: 4,
                              ),
                              child: Text(
                                'View Details',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.normal,
                                  color: const Color(0xFF28006D),
                                ),
                              ),
                            ),
                          ),

                          // Repeat Action Button (Node 10:4855)
                          if (record.hasRepeat)
                            Container(
                              height: 40,
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(9999),
                                gradient: const LinearGradient(
                                  begin: Alignment.topCenter,
                                  end: Alignment.bottomCenter,
                                  colors: [
                                    Color(0xFFA44CFF),
                                    Color(0xFF5B14B8),
                                  ],
                                ),
                                boxShadow: const [
                                  BoxShadow(
                                    color: Color.fromRGBO(91, 20, 184, 0.25),
                                    blurRadius: 6,
                                    offset: Offset(0, 2),
                                  ),
                                ],
                              ),
                              child: Material(
                                color: Colors.transparent,
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(9999),
                                  onTap: () {
                                    Navigator.pushNamed(
                                      context,
                                      AppRoutes.prescriptionBuilder,
                                      arguments: {
                                        if (_patient != null) 'patient': _patient,
                                        'bookingAccountId': record.patientProfileId ?? _bookingAccountId ?? '',
                                        'patientProfileId': record.patientProfileId ?? _bookingAccountId ?? '',
                                        'familyMemberId': record.familyMemberId ?? _familyMemberId,
                                        'recipientType': record.recipientType ?? _recipientType,
                                        'clinicalSubjectType': record.recipientType ?? _recipientType,
                                        'clinicalSubjectId': _clinicalSubjectId ??
                                            record.familyMemberId ??
                                            _familyMemberId ??
                                            record.patientProfileId ??
                                            _bookingAccountId,
                                        'clinicalSubjectName': record.clinicalSubjectName ?? _patient?.name,
                                        'repeatItems': record.rawItems ??
                                            [
                                              {
                                                'drugName': record.medicationName,
                                                'dosage': '',
                                                'frequency': 'Once Daily (OD)',
                                                'durationDays': 30,
                                                'route': 'ORAL',
                                                'instructions': record.sig,
                                              },
                                            ],
                                      },
                                    );
                                  },
                                  child: Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.replay_rounded,
                                          size: 15,
                                          color: Colors.white,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          'Repeat',
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 14,
                                            fontWeight: FontWeight.normal,
                                            color: Colors.white,
                                          ),
                                        ),
                                      ],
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
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusPill(String status) {
    final lower = status.toLowerCase();
    final isActive = lower == 'active';
    final isCompleted = lower == 'completed';

    Color bg;
    Color border;
    Color textColor;

    if (isActive) {
      bg = const Color(0xFF59D8E5);
      border = const Color(0xFF006971);
      textColor = const Color(0xFF006971);
    } else if (isCompleted) {
      bg = const Color(0xFFE1E3E4);
      border = const Color(0xFFCBC4D4);
      textColor = const Color(0xFF494552);
    } else {
      bg = const Color(0xFFFFD8D8);
      border = const Color(0xFFBA1A1A);
      textColor = const Color(0xFFBA1A1A);
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 5),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: border, width: 1),
      ),
      child: Text(
        status,
        style: GoogleFonts.plusJakartaSans(
          fontSize: 14,
          fontWeight: FontWeight.normal,
          color: textColor,
        ),
      ),
    );
  }

  Widget _buildBottomNavigationShell(BuildContext context) {
    return const Positioned(
      bottom: 0,
      left: 0,
      right: 0,
      child: AppBottomNav(currentIndex: 1),
    );
  }
}

/// Custom painter for the medicine jar icon inside the timeline circle (Node 10:4864 / 10:4888).
class MedicineJarPainter extends CustomPainter {
  final Color color;

  const MedicineJarPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    final scaleX = size.width / 14.0;
    final scaleY = size.height / 18.0;

    canvas.save();
    canvas.scale(scaleX, scaleY);

    // SVG path: M5.5 14.5H8.5V12H11V9H8.5V6.5H5.5V9H3V12H5.5V14.5V14.5
    // M2 18C1.45 18 0.979167 17.8042 0.5875 17.4125C0.195833 17.0208 0 16.55 0 16V5C0 4.45 0.195833 3.97917 0.5875 3.5875C0.979167 3.19583 1.45 3 2 3H12C12.55 3 13.0208 3.19583 13.4125 3.5875C13.8042 3.97917 14 4.45 14 5V16C14 16.55 13.8042 17.0208 13.4125 17.4125C13.0208 17.8042 12.55 18 12 18H2V18
    // M1 2V0H13V2H1V2
    final path = Path()..fillType = PathFillType.evenOdd;

    // Cutout plus cross
    path.moveTo(5.5, 14.5);
    path.lineTo(8.5, 14.5);
    path.lineTo(8.5, 12);
    path.lineTo(11, 12);
    path.lineTo(11, 9);
    path.lineTo(8.5, 9);
    path.lineTo(8.5, 6.5);
    path.lineTo(5.5, 6.5);
    path.lineTo(5.5, 9);
    path.lineTo(3, 9);
    path.lineTo(3, 12);
    path.lineTo(5.5, 12);
    path.close();

    // Bottle body: RRect from (0,3) to (14,18) with radius 2
    path.addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(0, 3, 14, 15),
        const Radius.circular(2),
      ),
    );

    // Top cap: (1, 0) to (13, 2)
    path.addRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1, 0, 12, 2),
        const Radius.circular(0.5),
      ),
    );

    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant MedicineJarPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
