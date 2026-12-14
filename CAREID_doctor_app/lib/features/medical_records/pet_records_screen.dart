import 'package:flutter/material.dart';
import '../../core/routes/app_routes.dart';
import '../../core/services/session_service.dart';
import '../../core/theme/app_responsive.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';
import 'filter_records_bottom_sheet.dart';
import 'pet_document_detail_screen.dart';

/// PET Records Screen
/// Exact Figma Source of Truth: Node 10:7985 ("Pet Records - Timeline")
/// CAREID-AIO-FIGMA: https://www.figma.com/design/9nUU700n9WAPQAXoGT17N6/CAREID-AIO-FIGMA?node-id=10-7985&m=dev
class PetRecordsScreen extends StatefulWidget {
  final Patient? patientArg;

  const PetRecordsScreen({super.key, this.patientArg});

  @override
  State<PetRecordsScreen> createState() => _PetRecordsScreenState();
}

class _PetRecordsScreenState extends State<PetRecordsScreen> {
  // ignore: unused_field
  static const int _defaultCategoryIndex = 0;
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  bool _isNavigating = false;
  bool _didInitRoute = false;
  bool _isLoading = true;
  bool _isVetSession = false;
  bool _lockedToPet = false;
  bool _accessDenied = false;
  String? _appointmentId;
  String? _appointmentNumber;
  String? _appointmentStatus;
  bool _isCompletingConsultation = false;

  bool get _isConsultationMode =>
      _appointmentId != null && _appointmentId!.trim().isNotEmpty;

  bool get _canAuthorConsultation =>
      _isVetSession &&
      _selectedPet != null &&
      _isConsultationMode &&
      _appointmentStatus != 'COMPLETED';
  String? _errorMessage;
  List<PetItem> _pets = const [];
  PetItem? _selectedPet;
  List<PetClinicalRecordItem> _clinicalRecords = const [];
  List<PetVaccinationItem> _vaccinations = const [];
  List<Map<String, dynamic>> _petDocuments = const [];

  /// Categories matching Figma node 10:8032 (non-vet fallback unused in vet PetRecords)
  // ignore: unused_field
  final List<String> _categories = [
    'All Records',
    'Medical',
    'Dental',
    'Vision',
  ];

  int _selectedCategoryIndex = 0; // "All Records"

  static const List<String> _vetCategories = [
    'All Records',
    'Clinical Record',
    'Medical Record',
    'Vaccination',
  ];

  List<String> get _activeCategories => _vetCategories;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode();
    _searchController.addListener(() {
      setState(() {});
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitRoute) return;
    _didInitRoute = true;
    String? initialPetId;
    if (widget.patientArg != null) {
      initialPetId = widget.patientArg!.id;
    } else {
      final args = ModalRoute.of(context)?.settings.arguments;
      if (args is Patient) {
        initialPetId = args.id;
      } else if (args is PetItem) {
        initialPetId = args.id;
      } else if (args is String) {
        initialPetId = args;
      } else if (args is Map<String, dynamic>) {
        if (args['lockedToPet'] == true || args['source']?.toString() == 'qr_scan') {
          _lockedToPet = true;
          _selectedCategoryIndex = 0; // "Medical"
        }
        if (args['appointmentId'] is String && (args['appointmentId'] as String).trim().isNotEmpty) {
          _appointmentId = (args['appointmentId'] as String).trim();
          _lockedToPet = true;
          _selectedCategoryIndex = 0;
        }
        if (args['consultationMode'] == true) {
          _lockedToPet = true;
        }
        if (args['appointmentNumber'] is String && (args['appointmentNumber'] as String).trim().isNotEmpty) {
          _appointmentNumber = (args['appointmentNumber'] as String).trim();
        }
        if (args['appointmentStatus'] is String && (args['appointmentStatus'] as String).trim().isNotEmpty) {
          _appointmentStatus = (args['appointmentStatus'] as String).trim().toUpperCase();
        }
        if (args['petId'] is String) {
          initialPetId = args['petId'] as String;
        } else if (args['patient'] is Patient) {
          initialPetId = (args['patient'] as Patient).id;
        } else if (args['patientId'] is String) {
          initialPetId = args['patientId'] as String;
        }
      }
    }
    _loadLivePets(initialPetId: initialPetId);
  }

  Future<void> _loadLivePets({String? initialPetId}) async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
        _accessDenied = false;
      });
    }
    try {
      final isVet = await SessionService().isVeterinarianSession();
      if (_lockedToPet) {
        if (initialPetId == null || initialPetId.trim().isEmpty) {
          if (!mounted) return;
          setState(() {
            _isVetSession = isVet;
            _pets = const [];
            _selectedPet = null;
            _clinicalRecords = const [];
            _vaccinations = const [];
            _petDocuments = const [];
            _accessDenied = true;
            _errorMessage = 'Verified pet identity is required.';
            _isLoading = false;
          });
          return;
        }
        final scannedPet = await PetService().getPetById(initialPetId.trim());
        if (scannedPet == null) {
          if (!mounted) return;
          setState(() {
            _isVetSession = isVet;
            _pets = const [];
            _selectedPet = null;
            _clinicalRecords = const [];
            _vaccinations = const [];
            _petDocuments = const [];
            _accessDenied = true;
            _errorMessage = 'Access denied or pet profile is unavailable.';
            _isLoading = false;
          });
          return;
        }
        if (!mounted) return;
        setState(() {
          _isVetSession = isVet;
          _pets = [scannedPet];
          _selectedPet = scannedPet;
        });
        await _loadPetChart(scannedPet.id);
        return;
      }

      final pets = isVet
          ? await PetService().getVeterinaryPetsDirectory(limit: 100)
          : await PetService().getPets();
      PetItem? selected;
      if (pets.isNotEmpty) {
        if (initialPetId != null && initialPetId.isNotEmpty) {
          for (final pet in pets) {
            if (pet.id == initialPetId) {
              selected = pet;
              break;
            }
          }
        }
        selected ??= pets.first;
      }
      if (!mounted) return;
      setState(() {
        _isVetSession = isVet;
        _pets = pets;
        _selectedPet = selected;
      });
      if (selected != null) {
        await _loadPetChart(selected.id);
      } else if (mounted) {
        setState(() {
          _clinicalRecords = const [];
          _vaccinations = const [];
          _isLoading = false;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load pet records right now.';
        _isLoading = false;
      });
    }
  }

  Future<void> _loadPetChart(String petId) async {
    if (mounted) {
      setState(() {
        _isLoading = true;
        _errorMessage = null;
      });
    }
    try {
      final petDetail = await PetService().getPetById(petId);
      List<PetClinicalRecordItem> records =
          petDetail?.clinicalRecords ?? const [];
      List<PetVaccinationItem> vaccinations =
          petDetail?.vaccinations ?? const [];
      if (records.isEmpty || vaccinations.isEmpty) {
        final results = await Future.wait([
          if (records.isEmpty)
            PetService().getPetClinicalRecords(petId)
          else
            Future.value(records),
          if (vaccinations.isEmpty)
            PetService().getPetVaccinations(petId)
          else
            Future.value(vaccinations),
        ]);
        records = results[0] as List<PetClinicalRecordItem>;
        vaccinations = results[1] as List<PetVaccinationItem>;
      }
      final documentsFuture = PetService()
          .getPetDocuments(petId)
          .catchError((_) => <Map<String, dynamic>>[]);
      final documents = await documentsFuture;
      if (!mounted) return;
      setState(() {
        if (petDetail != null) {
          _selectedPet = petDetail;
        }
        _clinicalRecords = records;
        _vaccinations = vaccinations;
        _petDocuments = documents;
        _isLoading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _errorMessage = 'Unable to load pet clinical chart.';
        _isLoading = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _searchFocusNode.dispose();
    super.dispose();
  }

  Patient _resolvePatient(BuildContext context) {
    if (widget.patientArg != null) return widget.patientArg!;
    final pet = _selectedPet;
    if (pet != null) {
      return Patient(
        id: pet.id,
        name: pet.name,
        careId: pet.microchipNumber ?? pet.id,
        age: pet.age ?? 0,
        gender: pet.gender ?? 'Unknown',
        bloodGroup: pet.species,
        clinicalSubjectType: 'PET',
        guardianName: pet.ownerName,
      );
    }
    return const Patient(
      id: 'pet',
      name: 'Pet Patient',
      careId: '',
      age: 0,
      gender: 'Unknown',
      bloodGroup: 'Pet',
      clinicalSubjectType: 'PET',
    );
  }

  String _formatDateLabel(DateTime? dt) {
    if (dt == null) return 'Date unavailable';
    final local = dt.toLocal();
    const months = [
      'Jan',
      'Feb',
      'Mar',
      'Apr',
      'May',
      'Jun',
      'Jul',
      'Aug',
      'Sep',
      'Oct',
      'Nov',
      'Dec',
    ];
    return '${months[local.month - 1]} ${local.day}, ${local.year}';
  }

  List<_PetTimelineItem> _getPetTimelineItems(Patient patient) {
    final activeCategories = _activeCategories;
    final category = activeCategories[
        _selectedCategoryIndex.clamp(0, activeCategories.length - 1)];

    final List<_PetTimelineItem> items = [];
    final includeEncounters =
        category == 'All Records' || category == 'Clinical Record';
    final includeVaccinations =
        category == 'All Records' || category == 'Vaccination';

    if (includeEncounters) {
      for (int i = 0; i < _clinicalRecords.length; i++) {
        final rec = _clinicalRecords[i];
        final vitalsParts = <String>[];
        if (rec.weightKg != null) vitalsParts.add('${rec.weightKg} kg');
        if (rec.temperatureC != null) vitalsParts.add('${rec.temperatureC} °C');
        final subtitleParts = <String>[
          if (rec.treatmentPlan != null && rec.treatmentPlan!.trim().isNotEmpty)
            rec.treatmentPlan!.trim(),
          if (vitalsParts.isNotEmpty) vitalsParts.join(' • '),
        ];
        final notesText = [
          if (rec.treatmentPlan != null && rec.treatmentPlan!.trim().isNotEmpty)
            'Treatment Plan: ${rec.treatmentPlan!.trim()}',
          if (rec.notes != null && rec.notes!.trim().isNotEmpty)
            'Notes: ${rec.notes!.trim()}',
          if (vitalsParts.isNotEmpty) 'Vitals: ${vitalsParts.join(', ')}',
        ].join('\n');

        items.add(
          _PetTimelineItem(
            record: MedicalRecordItem(
              id: rec.id,
              patientId: patient.id,
              title: rec.diagnosis,
              category: 'Veterinary Encounter',
              date: _formatDateLabel(DateTime.tryParse(rec.createdAt)),
              doctor: rec.doctorName ?? 'Veterinarian',
              facility: 'CareID Veterinary Clinic',
              summary: notesText.isNotEmpty ? notesText : rec.diagnosis,
            ),
            subtitle: subtitleParts.isNotEmpty
                ? subtitleParts.join(' • ')
                : 'Veterinary Clinical Encounter',
            status: 'Encounter',
            isVerified: true,
            isLatest: i == 0,
            iconData: Icons.medical_services_outlined,
          ),
        );
      }
    }

    if (includeVaccinations) {
      for (final vax in _vaccinations) {
        final dueDate =
            vax.dueDate != null ? DateTime.tryParse(vax.dueDate!) : null;
        final dueLabel = dueDate != null
            ? 'Next due: ${_formatDateLabel(dueDate)}'
            : 'Next due: Not scheduled';
        final administeredDate = DateTime.tryParse(vax.administeredDate);
        items.add(
          _PetTimelineItem(
            record: MedicalRecordItem(
              id: vax.id,
              patientId: patient.id,
              title: vax.vaccineName,
              category: 'Vaccination',
              date: _formatDateLabel(administeredDate),
              doctor: vax.veterinarian ?? 'CareID Veterinary',
              facility: vax.clinicName ?? 'CareID Veterinary Clinic',
              summary: [
                'Vaccine: ${vax.vaccineName}',
                'Administered: ${_formatDateLabel(administeredDate)}',
                dueLabel,
                if (vax.batchNumber != null && vax.batchNumber!.isNotEmpty)
                  'Batch: ${vax.batchNumber}',
              ].join('\n'),
            ),
            subtitle: dueLabel,
            status: 'Vaccination',
            isVerified: true,
            isLatest: items.isEmpty,
            iconData: Icons.vaccines_outlined,
          ),
        );
      }
    }

    for (final doc in _petDocuments) {
      final docCat = (doc['category'] ?? 'MEDICAL_RECORD').toString().toUpperCase();
      final normalizedDocCat = docCat == 'MEDICAL' ? 'MEDICAL_RECORD' : docCat;
      final matchesCategory =
          category == 'All Records' ||
          (category == 'Clinical Record' && normalizedDocCat == 'CLINICAL_RECORD') ||
          (category == 'Medical Record' && normalizedDocCat == 'MEDICAL_RECORD') ||
          (category == 'Vaccination' && normalizedDocCat == 'VACCINATION');
      if (!matchesCategory) continue;

      final title = (doc['title'] ?? 'Uploaded Document').toString();
      final dateStr = (doc['recordDate'] ?? doc['createdAt'])?.toString();
      final parsedDate = dateStr != null ? DateTime.tryParse(dateStr) : null;
      final attachments = doc['attachments'] is List
          ? (doc['attachments'] as List).whereType<Map>().toList()
          : const <Map>[];
      final attachmentLabel = attachments.isNotEmpty
          ? (attachments.first['originalName'] ?? attachments.first['fileName'] ?? 'Attached document').toString()
          : normalizedDocCat.replaceAll('_', ' ');
      final notes = (doc['description'] ?? doc['notes'] ?? '').toString().trim();

      items.add(
        _PetTimelineItem(
          record: MedicalRecordItem(
            id: (doc['id'] ?? '').toString(),
            patientId: patient.id,
            title: title,
            category: normalizedDocCat.replaceAll('_', ' '),
            date: _formatDateLabel(parsedDate),
            doctor: (doc['doctorName'] ?? 'Guardian Upload').toString(),
            facility: (doc['facilityName'] ?? 'Patient App Upload').toString(),
            summary: notes.isNotEmpty ? notes : attachmentLabel,
          ),
          subtitle: attachmentLabel,
          status: normalizedDocCat == 'VACCINATION'
              ? 'Vaccination'
              : (normalizedDocCat == 'CLINICAL_RECORD'
                  ? 'Clinical Record'
                  : 'Medical Record'),
          isVerified: doc['isVerified'] == true,
          isLatest: items.isEmpty,
          iconData: normalizedDocCat == 'VACCINATION'
              ? Icons.vaccines_outlined
              : (normalizedDocCat == 'CLINICAL_RECORD'
                  ? Icons.medical_services_outlined
                  : Icons.description_outlined),
          documentData: doc,
        ),
      );
    }

    final query = _searchController.text.trim().toLowerCase();
    if (query.isEmpty) return items;

    return items.where((item) {
      final r = item.record;
      return r.title.toLowerCase().contains(query) ||
          item.subtitle.toLowerCase().contains(query) ||
          r.doctor.toLowerCase().contains(query) ||
          r.facility.toLowerCase().contains(query) ||
          r.date.toLowerCase().contains(query);
    }).toList();
  }

  void _openFilterSheet() {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) => const FilterRecordsBottomSheet(),
    );
  }

  @override
  Widget build(BuildContext context) {
    final patient = _resolvePatient(context);
    final petItems = _getPetTimelineItems(patient);

    return Scaffold(
      body: Container(
        width: double.infinity,
        height: double.infinity,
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
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Main Scrollable Canvas
              Positioned.fill(
                child: Column(
                  children: [
                    // 1. Header - TopAppBar (Figma Node 10:8013)
                    _buildTopAppBar(context),

                    // Scrollable Timeline Body
                    Expanded(
                      child: SingleChildScrollView(
                        padding: EdgeInsets.fromLTRB(
                          AppResponsive.horizontalPadding(context),
                          20,
                          AppResponsive.horizontalPadding(context),
                          AppResponsive.bottomNavClearance(context),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            // 2. Heading + Consultation Actions (stacked cleanly at narrow widths)
                            _buildHeading(),
                            if (_canAuthorConsultation) ...[
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton.icon(
                                      key: const Key('add_vet_vaccination_button'),
                                      onPressed: _openAddVaccinationSheet,
                                      icon: const Icon(Icons.vaccines_outlined, size: 16),
                                      label: const Text('Vaccine'),
                                      style: OutlinedButton.styleFrom(
                                        foregroundColor: const Color(0xFF006971),
                                        side: const BorderSide(color: Color(0xFF006971)),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 10,
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Expanded(
                                    child: FilledButton.icon(
                                      key: const Key('add_vet_encounter_button'),
                                      onPressed: _openAddEncounterSheet,
                                      icon: const Icon(Icons.add, size: 18),
                                      label: const Text('Encounter'),
                                      style: FilledButton.styleFrom(
                                        backgroundColor: const Color(0xFF28006D),
                                        foregroundColor: Colors.white,
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 10,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ],
                            if (_isVetSession && _appointmentId != null) ...[
                              const SizedBox(height: 12),
                              _buildActiveConsultationBanner(),
                            ],
                            const SizedBox(height: 16),

                            // Pet selector & summary card
                            _buildPetSelectorAndSummary(),
                            const SizedBox(height: 16),

                            // 3. Search Bar with Filter (Figma Node 10:8025)
                            _buildSearchBar(),
                            const SizedBox(height: 24),

                            // 4. Horizontal Category Chips (Figma Node 10:8032)
                            _buildCategoryChips(context, patient),
                            const SizedBox(height: 32),

                            // 5. Timeline Section (Figma Node 10:8045)
                            if (_isLoading)
                              const Padding(
                                padding: EdgeInsets.symmetric(vertical: 48),
                                child: Center(
                                  child: CircularProgressIndicator(),
                                ),
                              )
                            else if (_errorMessage != null)
                              Center(
                                child: Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 32,
                                  ),
                                  child: Column(
                                    children: [
                                      if (_accessDenied) ...[
                                        const Icon(
                                          Icons.lock_outline_rounded,
                                          size: 40,
                                          color: Color(0xFFBA1A1A),
                                        ),
                                        const SizedBox(height: 8),
                                      ],
                                      Text(
                                        _errorMessage!,
                                        textAlign: TextAlign.center,
                                        style: const TextStyle(
                                          fontFamily: 'Plus Jakarta Sans',
                                          color: Color(0xFFBA1A1A),
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 12),
                                      OutlinedButton(
                                        onPressed: () => _loadLivePets(
                                          initialPetId: _selectedPet?.id,
                                        ),
                                        child: const Text('Retry'),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                            else ...[
                              _buildTimelineSection(petItems),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // 6. Floating Bottom Navigation Shell (Figma Node 10:7986)
              const Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: AppBottomNav(currentIndex: 1),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ==========================================
  // 1. TopAppBar (Figma Node 10:8013)
  // Height: 56px, #F8F9FA, shadow, back, logo, avatar
  // ==========================================
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Back Button (Node 10:8015)
          GestureDetector(
            onTap: () => Navigator.maybePop(context),
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 36,
              height: 36,
              alignment: Alignment.center,
              child: const Icon(
                Icons.arrow_back_rounded,
                color: Color(0xFF28006D),
                size: 24,
              ),
            ),
          ),

          // Center CareID Logo (Node 10:8019)
          Image.asset(
            'assets/images/careid_logo.png',
            height: 26,
            fit: BoxFit.contain,
            errorBuilder: (context, error, stackTrace) {
              return RichText(
                text: const TextSpan(
                  children: [
                    TextSpan(
                      text: 'Care',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF003882),
                      ),
                    ),
                    TextSpan(
                      text: 'ID',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF00A2D3),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),

          // Doctor Profile Picture (Node 10:8020)
          GestureDetector(
            onTap: () {
              Navigator.pushNamed(context, AppRoutes.doctorProfile);
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              width: 37,
              height: 40,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
              ),
              child: ClipOval(
                child: Image.asset(
                  'assets/images/doctor_profile_avatar_appbar.png',
                  fit: BoxFit.cover,
                  errorBuilder: (context, error, stackTrace) => Container(
                    color: const Color(0xFFE1E3E4),
                    child: const Icon(
                      Icons.person,
                      color: Color(0xFF494552),
                      size: 22,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 2. Large Heading (Figma Node 10:8023)
  // Text: "Pet Records", 36-40px bold #5B14B8
  // ==========================================
  Widget _buildHeading() {
    final petName = _selectedPet?.name.trim() ?? '';
    final title = _isConsultationMode
        ? (petName.isNotEmpty ? 'Consultation — $petName' : 'Consultation')
        : 'Pet Records';
    return Text(
      title,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: TextStyle(
        fontFamily: 'Plus Jakarta Sans',
        fontSize: _isConsultationMode ? 24 : 36,
        fontWeight: FontWeight.w700,
        color: const Color(0xFF5B14B8),
        height: 1.2,
        letterSpacing: _isConsultationMode ? -0.4 : -0.8,
      ),
    );
  }

  // ==========================================
  // 3. Search Bar with Filter Icon (Figma Node 10:8025)
  // Full pill, white, border rgba(203,196,212,0.5)
  // ==========================================
  Widget _buildSearchBar() {
    return Container(
      height: 48,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(
          color: const Color(0x80CBC4D4), // rgba(203,196,212,0.5)
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Row(
        children: [
          const Padding(
            padding: EdgeInsets.only(left: 16, right: 10),
            child: Icon(
              Icons.search_rounded,
              size: 20,
              color: Color(0xFF494552),
            ),
          ),
          Expanded(
            child: TextField(
              controller: _searchController,
              focusNode: _searchFocusNode,
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 15,
                color: Color(0xFF191C1D),
              ),
              decoration: const InputDecoration(
                hintText: 'Search records, labs, doctors...',
                hintStyle: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 15,
                  color: Color(0x99494552),
                ),
                border: InputBorder.none,
                isDense: true,
                contentPadding: EdgeInsets.zero,
              ),
            ),
          ),
          if (_searchController.text.isNotEmpty)
            GestureDetector(
              onTap: () => _searchController.clear(),
              behavior: HitTestBehavior.opaque,
              child: const Padding(
                padding: EdgeInsets.symmetric(horizontal: 8),
                child: Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: Color(0xFF494552),
                ),
              ),
            ),
          GestureDetector(
            onTap: _openFilterSheet,
            behavior: HitTestBehavior.opaque,
            child: const Padding(
              padding: EdgeInsets.only(left: 4, right: 16),
              child: Icon(
                Icons.tune_rounded,
                size: 22,
                color: Color(0xFF494552),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // 4. Horizontal Category Chips (Figma Node 10:8032)
  // Height: 38px, Pets is Active (#006971)
  // ==========================================
  Widget _buildCategoryChips(BuildContext context, Patient patient) {
    final activeCategories = _activeCategories;
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      clipBehavior: Clip.none,
      child: Row(
        children: List.generate(activeCategories.length, (index) {
          final isSelected = _selectedCategoryIndex == index;
          final title = activeCategories[index];

          return Padding(
            padding: const EdgeInsets.only(right: 8),
            child: GestureDetector(
              onTap: () {
                if (!_lockedToPet &&
                    !_isVetSession &&
                    (title == 'All Records' || title == 'Medical')) {
                  if (_isNavigating) return;
                  _isNavigating = true;
                  Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.medicalRecords,
                    arguments: patient,
                  );
                } else if (!_lockedToPet && !_isVetSession && title == 'Dental') {
                  if (_isNavigating) return;
                  _isNavigating = true;
                  Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.dentalRecords,
                    arguments: patient,
                  );
                } else if (!_lockedToPet && !_isVetSession && title == 'Vision') {
                  if (_isNavigating) return;
                  _isNavigating = true;
                  Navigator.pushReplacementNamed(
                    context,
                    AppRoutes.visionRecords,
                    arguments: patient,
                  );
                } else {
                  setState(() {
                    _selectedCategoryIndex = index;
                  });
                }
              },
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: isSelected ? 20 : 21,
                  vertical: 9,
                ),
                decoration: BoxDecoration(
                  color: isSelected ? const Color(0xFF006971) : Colors.white,
                  borderRadius: BorderRadius.circular(9999),
                  border: isSelected
                      ? null
                      : Border.all(
                          color: const Color(
                            0x66CBC4D4,
                          ), // rgba(203,196,212,0.4)
                          width: 1,
                        ),
                  boxShadow: const [
                    BoxShadow(
                      color: Color(0x0D000000), // rgba(0,0,0,0.05)
                      offset: Offset(0, 1),
                      blurRadius: 1,
                    ),
                  ],
                ),
                child: Center(
                  child: Text(
                    title,
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF494552),
                      letterSpacing: 0.1,
                      height: 1.42,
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

  // ==========================================
  // 5. Timeline Section (Figma Node 10:8045)
  // Continuous vertical track with node dots and cards
  // ==========================================
  Widget _buildTimelineSection(List<_PetTimelineItem> items) {
    if (items.isEmpty) {
      final activeCategories = _activeCategories;
      final selectedCategory = activeCategories[
          _selectedCategoryIndex.clamp(0, activeCategories.length - 1)];
      final emptyTitle = selectedCategory == 'Clinical Record'
          ? 'No clinical records available for this pet.'
          : (selectedCategory == 'Medical Record'
              ? 'No medical records available for this pet.'
              : (selectedCategory == 'Vaccination'
                  ? 'No vaccination records available for this pet.'
                  : 'No pet records found'));
      return Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 48),
          child: Column(
            children: [
              const Icon(Icons.pets_outlined, size: 48, color: Color(0xFFCBC4D4)),
              const SizedBox(height: 12),
              Text(
                emptyTitle,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF494552),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Try adjusting your search terms or category filter',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF7A7583),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Stack(
      children: [
        // Left Vertical Timeline Track (Node 10:8046)
        Positioned(
          left: 7,
          top: 10,
          bottom: 10,
          child: Container(
            width: 2,
            color: const Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
          ),
        ),

        // Timeline Cards Column
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: List.generate(items.length, (index) {
            final item = items[index];
            final record = item.record;
            final isFirst = index == 0;

            return Padding(
              padding: EdgeInsets.only(
                bottom: index == items.length - 1 ? 0 : 32,
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Node Dot Indicator (Node 10:8087 / 10:8128 / 10:8169)
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Container(
                      width: 16,
                      height: 16,
                      decoration: BoxDecoration(
                        color: isFirst
                            ? const Color(0xFF006971)
                            : const Color(0xFFCBC4D4),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: const Color(0xFFF8F9FA),
                          width: 4,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  // Main Content: Date Header + Record Card
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Date Header (Node 10:8051 / 10:8092 / 10:8133)
                        Padding(
                          padding: const EdgeInsets.only(left: 4, bottom: 8),
                          child: Text(
                            record.date,
                            style: TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: isFirst
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isFirst
                                  ? const Color(0xFF006971)
                                  : const Color(0xFF494552),
                              letterSpacing: 0.1,
                            ),
                          ),
                        ),

                        // Record Card (Node 10:8052 / 10:8093 / 10:8134)
                        GestureDetector(
                          onTap: () {
                            if (item.documentData != null && _selectedPet != null) {
                              Navigator.of(context).push(
                                MaterialPageRoute<void>(
                                  builder: (_) => PetDocumentDetailScreen(
                                    petId: _selectedPet!.id,
                                    petName: _selectedPet!.name,
                                    document: item.documentData!,
                                  ),
                                ),
                              );
                              return;
                            }
                            _showRecordDetailModal(record, item.subtitle);
                          },
                          behavior: HitTestBehavior.opaque,
                          child: Container(
                            padding: const EdgeInsets.all(20),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: const Color(
                                  0x33CBC4D4,
                                ), // rgba(203,196,212,0.2)
                                width: 1,
                              ),
                              boxShadow: const [
                                BoxShadow(
                                  color: Color(0x0D000000), // rgba(0,0,0,0.05)
                                  offset: Offset(0, 1),
                                  blurRadius: 1,
                                ),
                              ],
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                // Title Row with Icon & Verified Badge
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    // Record Icon in soft purple container (Node 10:8055)
                                    Container(
                                      width: 40,
                                      height: 40,
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0x1A3F1D8B,
                                        ), // rgba(63,29,139,0.1)
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: Icon(
                                        item.iconData,
                                        size: 20,
                                        color: const Color(0xFF5B14B8),
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Title & Subtitle
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            record.title,
                                            style: const TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 18,
                                              fontWeight: FontWeight.w600,
                                              color: Color(0xFF191C1D),
                                              height: 1.3,
                                              letterSpacing: 0.04,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            item.subtitle,
                                            style: const TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 14,
                                              fontWeight: FontWeight.w400,
                                              color: Color(0xFF494552),
                                              letterSpacing: 0.04,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),

                                    // Verified Badge (Node 10:8063 / 10:8104 / 10:8145)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: const Color(
                                          0x8076F1FF,
                                        ), // rgba(118,241,255,0.5)
                                        borderRadius: BorderRadius.circular(
                                          9999,
                                        ),
                                      ),
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: const [
                                          Icon(
                                            Icons.verified_rounded,
                                            size: 13,
                                            color: Color(0xFF006D76),
                                          ),
                                          SizedBox(width: 4),
                                          Text(
                                            'Verified',
                                            style: TextStyle(
                                              fontFamily: 'Plus Jakarta Sans',
                                              fontSize: 12,
                                              fontWeight: FontWeight.w500,
                                              color: Color(0xFF006D76),
                                              letterSpacing: 0.5,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),

                                // Divider (Node 10:8068)
                                Container(
                                  margin: const EdgeInsets.symmetric(
                                    vertical: 16,
                                  ),
                                  height: 1,
                                  color: const Color(
                                    0x1ACBC4D4,
                                  ), // rgba(203,196,212,0.1)
                                ),

                                // Facility & Physician Metadata Row (Node 10:8068)
                                Row(
                                  children: [
                                    // Facility
                                    Expanded(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Padding(
                                            padding: EdgeInsets.only(top: 2),
                                            child: Icon(
                                              Icons.domain_outlined,
                                              size: 14,
                                              color: Color(0xFF494552),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Facility',
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Plus Jakarta Sans',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: Color(0xFF494552),
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  record.facility,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        'Plus Jakarta Sans',
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w500,
                                                    color: Color(0xFF191C1D),
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 12),

                                    // Physician
                                    Expanded(
                                      child: Row(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          const Padding(
                                            padding: EdgeInsets.only(top: 2),
                                            child: Icon(
                                              Icons.medical_services_outlined,
                                              size: 14,
                                              color: Color(0xFF494552),
                                            ),
                                          ),
                                          const SizedBox(width: 8),
                                          Expanded(
                                            child: Column(
                                              crossAxisAlignment:
                                                  CrossAxisAlignment.start,
                                              children: [
                                                const Text(
                                                  'Physician',
                                                  style: TextStyle(
                                                    fontFamily:
                                                        'Plus Jakarta Sans',
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: Color(0xFF494552),
                                                    letterSpacing: 0.5,
                                                  ),
                                                ),
                                                const SizedBox(height: 2),
                                                Text(
                                                  record.doctor,
                                                  style: const TextStyle(
                                                    fontFamily:
                                                        'Plus Jakarta Sans',
                                                    fontSize: 14,
                                                    fontWeight: FontWeight.w500,
                                                    color: Color(0xFF191C1D),
                                                  ),
                                                  maxLines: 2,
                                                  overflow:
                                                      TextOverflow.ellipsis,
                                                ),
                                              ],
                                            ),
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
                    ),
                  ),
                ],
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildPetSelectorAndSummary() {
    if (_pets.isEmpty) return const SizedBox.shrink();
    final pet = _selectedPet ?? _pets.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (!_lockedToPet && _pets.length > 1)
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              children: _pets.map((p) {
                final isSelected = p.id == pet.id;
                return Padding(
                  padding: const EdgeInsets.only(right: 8, bottom: 12),
                  child: ChoiceChip(
                    label: Text('${p.name} (${p.species})'),
                    selected: isSelected,
                    onSelected: (_) {
                      setState(() => _selectedPet = p);
                      _loadPetChart(p.id);
                    },
                    selectedColor: const Color(0xFF28006D),
                    labelStyle: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontWeight: FontWeight.w600,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF191C1D),
                    ),
                  ),
                );
              }).toList(),
            ),
          ),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: const Color(0xFFEAE7F2)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF3E8FF),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.pets_rounded,
                      color: Color(0xFF28006D),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pet.name,
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF191C1D),
                          ),
                        ),
                        Text(
                          [
                            pet.species,
                            if (pet.breed != null && pet.breed!.isNotEmpty)
                              pet.breed!,
                            if (pet.gender != null && pet.gender!.isNotEmpty)
                              pet.gender!,
                          ].join(' • '),
                          style: const TextStyle(
                            fontFamily: 'Plus Jakarta Sans',
                            fontSize: 13,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (pet.weight != null)
                    _buildMetaPill('Weight: ${pet.weight} kg')
                  else
                    _buildMetaPill('Weight: Not recorded'),
                  if (pet.microchipNumber != null &&
                      pet.microchipNumber!.isNotEmpty)
                    _buildMetaPill('Microchip: ${pet.microchipNumber}'),
                  if (pet.ownerName != null && pet.ownerName!.isNotEmpty)
                    _buildMetaPill('Guardian: ${pet.ownerName}'),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetaPill(String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(9999),
        border: Border.all(color: const Color(0xFFE2E0E9)),
      ),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 12,
          fontWeight: FontWeight.w600,
          color: Color(0xFF494552),
        ),
      ),
    );
  }

  void _showRecordDetailModal(MedicalRecordItem record, String subtitle) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            20,
            20,
            MediaQuery.of(ctx).viewInsets.bottom + 28,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                record.title,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF191C1D),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                '${record.category} • ${record.date}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF006971),
                ),
              ),
              const SizedBox(height: 12),
              Text(
                record.summary.isNotEmpty ? record.summary : subtitle,
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 14,
                  color: Color(0xFF494552),
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Clinician: ${record.doctor}',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 13,
                  color: Color(0xFF494552),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _openAddEncounterSheet() async {
    final pet = _selectedPet;
    if (pet == null) return;
    final diagnosisCtrl = TextEditingController();
    final treatmentCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    final weightCtrl = TextEditingController();
    final tempCtrl = TextEditingController();
    bool submitting = false;
    String? formError;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.fromLTRB(
                20,
                20,
                20,
                MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'New Veterinary Encounter — ${pet.name}',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF191C1D),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: diagnosisCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Diagnosis *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: treatmentCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Treatment Plan',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: weightCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Weight (kg)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: tempCtrl,
                            keyboardType: const TextInputType.numberWithOptions(
                              decimal: true,
                            ),
                            decoration: const InputDecoration(
                              labelText: 'Temp (°C)',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Clinical Notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 8),
                      Text(
                        formError!,
                        style: const TextStyle(
                          color: Color(0xFFBA1A1A),
                          fontSize: 12,
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      child: FilledButton(
                        onPressed: submitting
                            ? null
                            : () async {
                                final diag = diagnosisCtrl.text.trim();
                                if (diag.isEmpty) {
                                  setModalState(
                                    () => formError = 'Diagnosis is required.',
                                  );
                                  return;
                                }
                                setModalState(() {
                                  submitting = true;
                                  formError = null;
                                });
                                final created = await PetService()
                                    .addPetClinicalRecord(
                                      petId: pet.id,
                                      diagnosis: diag,
                                      treatmentPlan:
                                          treatmentCtrl.text.trim().isNotEmpty
                                          ? treatmentCtrl.text.trim()
                                          : null,
                                      notes: notesCtrl.text.trim().isNotEmpty
                                          ? notesCtrl.text.trim()
                                          : null,
                                      weightKg: double.tryParse(
                                        weightCtrl.text.trim(),
                                      ),
                                      temperatureC: double.tryParse(
                                        tempCtrl.text.trim(),
                                      ),
                                      appointmentId: _appointmentId,
                                    );
                                if (!ctx.mounted) return;
                                if (created != null) {
                                  Navigator.pop(ctx);
                                  _loadPetChart(pet.id);
                                } else {
                                  setModalState(() {
                                    submitting = false;
                                    formError =
                                        'Failed to save encounter. Please verify your connection.';
                                  });
                                }
                              },
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF28006D),
                          padding: const EdgeInsets.symmetric(vertical: 14),
                        ),
                        child: Text(
                          submitting ? 'Saving...' : 'Save Encounter',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
  bool get _hasLinkedEncounterForAppointment {
    if (_appointmentId == null) return false;
    return _clinicalRecords.any((r) => r.appointmentId == _appointmentId);
  }

  String? get _linkedEncounterIdForAppointment {
    if (_appointmentId == null) return null;
    for (final r in _clinicalRecords) {
      if (r.appointmentId == _appointmentId) return r.id;
    }
    return null;
  }

  Widget _buildActiveConsultationBanner() {
    final isCompleted = _appointmentStatus == 'COMPLETED';
    final hasEncounter = _hasLinkedEncounterForAppointment;
    final statusLabel = isCompleted ? 'COMPLETED' : (_appointmentStatus ?? 'IN_PROGRESS');
    return Container(
      key: const Key('vet_active_consultation_banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: isCompleted ? const Color(0xFFE8F5E9) : const Color(0xFFF3E8FF),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isCompleted ? const Color(0xFF006971) : const Color(0xFF28006D).withValues(alpha: 0.25),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(
                isCompleted ? Icons.check_circle_outline : Icons.medical_services_outlined,
                size: 18,
                color: isCompleted ? const Color(0xFF006971) : const Color(0xFF28006D),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Appointment: ${(_appointmentNumber != null && _appointmentNumber!.isNotEmpty) ? _appointmentNumber! : _appointmentId!}\nStatus: $statusLabel',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: isCompleted ? const Color(0xFF006971) : const Color(0xFF28006D),
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
          if (!isCompleted) ...[
            const SizedBox(height: 6),
            Text(
              hasEncounter
                  ? 'Clinical encounter saved. Vaccination is optional.'
                  : 'Save a clinical encounter before completing this consultation.',
              style: const TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 12,
                color: Color(0xFF494552),
              ),
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              key: const Key('complete_vet_consultation_button'),
              onPressed: (hasEncounter && !_isCompletingConsultation)
                  ? _handleCompleteConsultation
                  : null,
              icon: _isCompletingConsultation
                  ? const SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : const Icon(Icons.task_alt_rounded, size: 18),
              label: Text(_isCompletingConsultation ? 'Completing...' : 'Complete Consultation'),
              style: FilledButton.styleFrom(
                backgroundColor: const Color(0xFF006971),
                foregroundColor: Colors.white,
                disabledBackgroundColor: const Color(0xFFD8D6DF),
                padding: const EdgeInsets.symmetric(vertical: 12),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Future<void> _handleCompleteConsultation() async {
    if (_appointmentId == null || _isCompletingConsultation) return;
    setState(() => _isCompletingConsultation = true);
    try {
      await AppointmentService().completeDocumentedConsultation(_appointmentId!);
      if (!mounted) return;
      setState(() {
        _appointmentStatus = 'COMPLETED';
        _isCompletingConsultation = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Veterinary consultation completed.'),
          backgroundColor: Color(0xFF006971),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _isCompletingConsultation = false);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(e.toString().replaceFirst('Exception: ', '')),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  void _openAddVaccinationSheet() {
    final pet = _selectedPet;
    if (pet == null || !_canAuthorConsultation) return;
    final now = DateTime.now();
    final todayLocal = DateTime(now.year, now.month, now.day);
    final defaultDate =
        '${todayLocal.year.toString().padLeft(4, '0')}-${todayLocal.month.toString().padLeft(2, '0')}-${todayLocal.day.toString().padLeft(2, '0')}';
    final nameCtrl = TextEditingController();
    final dateCtrl = TextEditingController(text: defaultDate);
    final doseCtrl = TextEditingController();
    final batchCtrl = TextEditingController();
    final dueCtrl = TextEditingController();
    final notesCtrl = TextEditingController();
    DateTime? selectedDueDate;
    bool submitting = false;
    String? formError;

    String formatYyyyMmDd(DateTime d) =>
        '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            return Padding(
              padding: EdgeInsets.only(
                left: 20,
                right: 20,
                top: 20,
                bottom: MediaQuery.of(ctx).viewInsets.bottom + 24,
              ),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Record Vaccination — ${pet.name}',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF28006D),
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Vaccine Name *',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('vet_vaccine_administered_date_field'),
                      controller: dateCtrl,
                      readOnly: true,
                      enableInteractiveSelection: false,
                      canRequestFocus: false,
                      decoration: const InputDecoration(
                        labelText: 'Administration Date (YYYY-MM-DD) *',
                        border: OutlineInputBorder(),
                        suffixIcon: Icon(Icons.lock_outline, size: 18),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: doseCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Dose',
                              hintText: 'e.g. 1 mL SC',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: TextField(
                            controller: batchCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Batch Number',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const Key('vet_vaccine_due_date_field'),
                      controller: dueCtrl,
                      readOnly: true,
                      enableInteractiveSelection: false,
                      canRequestFocus: false,
                      onTap: () async {
                        final picked = await showDatePicker(
                          context: ctx,
                          initialDate: selectedDueDate ?? todayLocal,
                          firstDate: todayLocal,
                          lastDate: DateTime(todayLocal.year + 25, 12, 31),
                        );
                        if (picked != null && ctx.mounted) {
                          setModalState(() {
                            selectedDueDate = DateTime(picked.year, picked.month, picked.day);
                            dueCtrl.text = formatYyyyMmDd(selectedDueDate!);
                          });
                        }
                      },
                      decoration: InputDecoration(
                        labelText: 'Next Due Date (YYYY-MM-DD)',
                        hintText: 'Select date',
                        border: const OutlineInputBorder(),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (dueCtrl.text.isNotEmpty)
                              IconButton(
                                key: const Key('vet_vaccine_due_date_clear'),
                                icon: const Icon(Icons.clear, size: 18),
                                tooltip: 'Clear date',
                                onPressed: () {
                                  setModalState(() {
                                    selectedDueDate = null;
                                    dueCtrl.clear();
                                  });
                                },
                              ),
                            IconButton(
                              key: const Key('vet_vaccine_due_date_picker_icon'),
                              icon: const Icon(Icons.calendar_today_outlined, size: 18),
                              tooltip: 'Select next due date',
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: selectedDueDate ?? todayLocal,
                                  firstDate: todayLocal,
                                  lastDate: DateTime(todayLocal.year + 25, 12, 31),
                                );
                                if (picked != null && ctx.mounted) {
                                  setModalState(() {
                                    selectedDueDate = DateTime(picked.year, picked.month, picked.day);
                                    dueCtrl.text = formatYyyyMmDd(selectedDueDate!);
                                  });
                                }
                              },
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (formError != null) ...[
                      const SizedBox(height: 10),
                      Text(
                        formError!,
                        style: const TextStyle(color: Color(0xFFBA1A1A), fontSize: 12),
                      ),
                    ],
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: submitting
                          ? null
                          : () async {
                              final vName = nameCtrl.text.trim();
                              final vDate = dateCtrl.text.trim();
                              if (vName.isEmpty || vDate.isEmpty) {
                                setModalState(() {
                                  formError = 'Vaccine name and administration date are required.';
                                });
                                return;
                              }
                              setModalState(() {
                                submitting = true;
                                formError = null;
                              });
                              try {
                                final created = await PetService().addPetVaccination(
                                  petId: pet.id,
                                  vaccineName: vName,
                                  administeredDate: vDate,
                                  dose: doseCtrl.text.trim().isNotEmpty ? doseCtrl.text.trim() : null,
                                  batchNumber: batchCtrl.text.trim().isNotEmpty ? batchCtrl.text.trim() : null,
                                  dueDate: dueCtrl.text.trim().isNotEmpty ? dueCtrl.text.trim() : null,
                                  notes: notesCtrl.text.trim().isNotEmpty ? notesCtrl.text.trim() : null,
                                  appointmentId: _appointmentId,
                                  clinicalRecordId: _linkedEncounterIdForAppointment,
                                );
                                if (!ctx.mounted) return;
                                if (created != null) {
                                  Navigator.pop(ctx);
                                  _loadPetChart(pet.id);
                                } else {
                                  setModalState(() {
                                    submitting = false;
                                    formError = 'Failed to save vaccination.';
                                  });
                                }
                              } catch (e) {
                                if (!ctx.mounted) return;
                                setModalState(() {
                                  submitting = false;
                                  formError = e.toString().replaceFirst('Exception: ', '');
                                });
                              }
                            },
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF006971),
                        padding: const EdgeInsets.symmetric(vertical: 14),
                      ),
                      child: Text(submitting ? 'Saving...' : 'Save Vaccination'),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }
}

class _PetTimelineItem {
  final MedicalRecordItem record;
  final String subtitle;
  final String status;
  final bool isVerified;
  final bool isLatest;
  final IconData iconData;
  final Map<String, dynamic>? documentData;

  const _PetTimelineItem({
    required this.record,
    required this.subtitle,
    required this.status,
    required this.isVerified,
    required this.isLatest,
    required this.iconData,
    this.documentData,
  });
}
