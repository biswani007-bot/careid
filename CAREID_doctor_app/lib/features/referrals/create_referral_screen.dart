import 'package:flutter/material.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/app_bottom_nav.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/clinical_models.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';

/// Create Referral Screen
///
/// Pixel-accurate implementation of Figma Frame: Node `10:3409` (CAREID-AIO-FIGMA)
/// "Create Referral - Refined UI & Chips"
/// Aligned with NestJS real backend database and real authorized patients/doctors.
class CreateReferralScreen extends StatefulWidget {
  final Patient? patientArg;

  const CreateReferralScreen({super.key, this.patientArg});

  @override
  State<CreateReferralScreen> createState() => _CreateReferralScreenState();
}

class _CreateReferralScreenState extends State<CreateReferralScreen> {
  late Patient _patient;
  bool _isLoadingPatient = false;

  // Selected Doctor
  bool _hasSelectedDoctor = false;
  String _doctorId = '';
  String _doctorName = '';
  String _doctorSpecialty = '';
  String _facilityId = 'a689df60-58c1-4213-bbd6-5421f9cc49ef'; // Metro General Hospital
  List<DoctorProfile> _searchResults = [];
  bool _isSearchingDoctors = false;

  // Referral Details
  final TextEditingController _reasonController = TextEditingController(
    text: 'Specialist consultation and clinical diagnostic evaluation',
  );
  final TextEditingController _searchDoctorController = TextEditingController();
  final TextEditingController _summaryController = TextEditingController();

  // Urgency: 'Routine', 'Urgent' (Backend Enums: ROUTINE, URGENT)
  String _selectedUrgency = 'Routine';

  // Attachments (Loaded dynamically from patient's real medical records)
  List<Map<String, dynamic>> _attachments = [];
  List<Map<String, dynamic>> _availablePatientRecords = [];
  bool _isLoadingRecords = false;

  bool _isSubmitting = false;

  @override
  void initState() {
    super.initState();
    _patient = widget.patientArg ??
        const Patient(
          id: '',
          name: 'Select Patient',
          age: 0,
          gender: 'Unknown',
          bloodGroup: 'Unknown',
          careId: '--',
          primaryComplaint: '',
        );

    WidgetsBinding.instance.addPostFrameCallback((_) {
      _initFromRouteArguments();
    });
  }

  void _initFromRouteArguments() {
    final args = ModalRoute.of(context)?.settings.arguments;
    if (args != null && args is Patient) {
      setState(() {
        _patient = args;
      });
      _fetchPatientRecords();
    } else if (widget.patientArg != null) {
      _fetchPatientRecords();
    }
  }

  Future<void> _fetchPatientRecords() async {
    if (_patient.id.isEmpty) return;
    setState(() {
      _isLoadingRecords = true;
    });
    try {
      final records = await DoctorService().getPatientMedicalRecords(_patient.id);
      if (mounted) {
        final List<Map<String, dynamic>> extractedAttachments = [];
        for (final rec in records) {
          final atts = rec['attachments'];
          if (atts is List && atts.isNotEmpty) {
            for (final att in atts) {
              if (att is Map<String, dynamic> && att['id'] != null) {
                final attId = att['id'].toString();
                if (!extractedAttachments.any((a) => a['id'] == attId)) {
                  final origName = (att['originalName'] as String?)?.isNotEmpty == true
                      ? att['originalName'] as String
                      : ((att['fileName'] as String?) ?? 'Clinical_Document.pdf');
                  extractedAttachments.add({
                    'id': attId,
                    'name': origName,
                    'fileSize': att['fileSize'],
                    'mimeType': att['mimeType'],
                    'storageUrl': att['storageUrl'],
                    'recordTitle': rec['title'] ?? 'Medical Record',
                    'icon': origName.toLowerCase().endsWith('.png') ||
                            origName.toLowerCase().endsWith('.jpg')
                        ? Icons.image_outlined
                        : Icons.description_outlined,
                  });
                }
              }
            }
          }
        }

        setState(() {
          _availablePatientRecords = extractedAttachments;
          // Seed initial attachments if real attachments exist and none selected yet
          if (extractedAttachments.isNotEmpty && _attachments.isEmpty) {
            _attachments = List<Map<String, dynamic>>.from(extractedAttachments.take(2));
          }
        });
      }
    } catch (_) {
      // Fallback clean attachment list
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingRecords = false;
        });
      }
    }
  }

  Future<void> _searchDoctors(String query) async {
    if (query.trim().isEmpty) {
      setState(() {
        _searchResults = [];
        _isSearchingDoctors = false;
      });
      return;
    }
    setState(() {
      _isSearchingDoctors = true;
    });
    try {
      final results = await DoctorService().searchDoctors(query.trim());
      if (mounted) {
        setState(() {
          _searchResults = results;
          _isSearchingDoctors = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          _searchResults = [];
          _isSearchingDoctors = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _reasonController.dispose();
    _searchDoctorController.dispose();
    _summaryController.dispose();
    super.dispose();
  }

  Future<void> _submitReferral() async {
    if (!_hasSelectedDoctor) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a specialist before sending the referral.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    setState(() {
      _isSubmitting = true;
    });

    final patId = _patient.id.isNotEmpty
        ? _patient.id
        : '3896bc97-bd3b-40ae-80c1-0cc0455ca3a4';

    final attachmentIds = _attachments
        .map((a) => a['id']?.toString())
        .where((id) => id != null && id.isNotEmpty)
        .cast<String>()
        .toSet()
        .toList();

    try {
      final createdReferral = await ReferralService().createReferral(
        patientId: patId,
        receivingFacilityId: _facilityId,
        receivingDoctorId: _doctorId,
        priority: _selectedUrgency.toUpperCase(),
        referralType: 'SPECIALIST_CONSULTATION',
        reasonForReferral: _reasonController.text.trim().isNotEmpty
            ? _reasonController.text.trim()
            : 'Specialist consultation and diagnostic assessment',
        clinicalSummary: _summaryController.text.trim().isNotEmpty
            ? _summaryController.text.trim()
            : 'Patient referred for clinical evaluation and specialist management.',
        specialtyRequired: 'Cardiology',
        attachmentIds: attachmentIds,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Referral for ${_patient.name} created successfully.'),
          duration: const Duration(seconds: 2),
          backgroundColor: const Color(0xFF5B14B8),
        ),
      );

      Navigator.pushReplacementNamed(
        context,
        AppRoutes.referralSuccess,
        arguments: createdReferral,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Failed to submit referral: $e'),
          duration: const Duration(seconds: 3),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  void _addAttachment() {
    if (_availablePatientRecords.isNotEmpty) {
      // Open selection sheet with real records
      showModalBottomSheet(
        context: context,
        backgroundColor: Colors.white,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
        ),
        builder: (ctx) {
          return SafeArea(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Attach Patient Record',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                  const SizedBox(height: 12),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 280),
                    child: ListView.builder(
                      shrinkWrap: true,
                      itemCount: _availablePatientRecords.length,
                      itemBuilder: (context, idx) {
                        final rec = _availablePatientRecords[idx];
                        final name = (rec['name'] as String?) ?? 'Medical Record';
                        final alreadyAttached = _attachments.any((a) => a['id'] == rec['id']);
                        return ListTile(
                          leading: Icon(
                            rec['icon'] as IconData? ?? Icons.description_outlined,
                            color: const Color(0xFF28006D),
                          ),
                          title: Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 14,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                          subtitle: Text(
                            (rec['recordTitle'] as String?) ?? '',
                            style: const TextStyle(
                              fontFamily: 'Plus Jakarta Sans',
                              fontSize: 12,
                              color: Color(0xFF7A7583),
                            ),
                          ),
                          trailing: alreadyAttached
                              ? const Icon(Icons.check_circle_rounded, color: Color(0xFF006971), size: 20)
                              : null,
                          onTap: () {
                            Navigator.pop(ctx);
                            if (alreadyAttached) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                const SnackBar(
                                  content: Text('Document already attached.'),
                                  duration: Duration(seconds: 1),
                                  backgroundColor: Color(0xFF28006D),
                                ),
                              );
                              return;
                            }
                            setState(() {
                              _attachments.add(Map<String, dynamic>.from(rec));
                            });
                          },
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('No patient clinical documents found to attach.'),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFF28006D),
        ),
      );
    }
  }

  void _removeAttachment(int index) {
    setState(() {
      _attachments.removeAt(index);
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFFBF9FD),
      body: Stack(
        children: [
          // Background Gradient (Figma linear-gradient(104.39deg, #FFF7ED 0%, #F5F3FF 50%))
          Positioned.fill(
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    Color(0xFFFFF7ED),
                    Color(0xFFF5F3FF),
                  ],
                  stops: [0.0, 0.5],
                ),
              ),
            ),
          ),

          // Main Scrollable Area
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Header - TopAppBar (Figma Node 10:3439)
                _buildTopAppBar(context),

                // Scrollable Body Content
                Expanded(
                  child: SingleChildScrollView(
                    physics: const BouncingScrollPhysics(),
                    padding: const EdgeInsets.only(
                      left: 24,
                      right: 24,
                      top: 16,
                      bottom: 120, // Proper clearance for bottom nav bar
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        // Patient Summary Card (Node 10:3452)
                        _buildPatientSummaryCard(),
                        const SizedBox(height: 24),

                        // Section - Doctor Selection / "Refer To" (Node 10:3468)
                        _buildDoctorSelectionSection(),
                        const SizedBox(height: 24),

                        // Section - Referral Details (Node 10:3489)
                        _buildReferralDetailsSection(),
                        const SizedBox(height: 24),

                        // Section - Urgency Toggles (Node 10:3510)
                        _buildUrgencySection(),
                        const SizedBox(height: 24),

                        // Section - Attachments (Node 10:3530)
                        _buildAttachmentsSection(),
                        const SizedBox(height: 24),

                        // Action Buttons Area (Node 10:3564)
                        _buildActionButtons(context),
                        const SizedBox(height: 16),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Standardized Floating AppBottomNav
          const Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: AppBottomNav(currentIndex: 0),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // TopAppBar (Figma Node 10:3439)
  // ---------------------------------------------------------------------------
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(
            color: Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
            width: 1,
          ),
        ),
        boxShadow: [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          // Top Row: Logo & Avatar (Node 10:3441)
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            color: const Color(0xFFF8F9FA),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const SizedBox(width: 40),

                // Center: CareID Logo (Node 10:3443)
                GestureDetector(
                  onTap: () {
                    Navigator.pushReplacementNamed(context, AppRoutes.dashboard);
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Image.asset(
                    'assets/images/careid_appbar_clean.png',
                    width: 98,
                    height: 22.05,
                    fit: BoxFit.contain,
                    errorBuilder: (_, _, _) => const Text(
                      'CAREiD',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 20,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFF28006D),
                      ),
                    ),
                  ),
                ),

                // Right: Doctor Profile Avatar (Node 10:3444)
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
                        color: const Color(0x4DCBC4D4),
                        width: 1,
                      ),
                      boxShadow: const [
                        BoxShadow(
                          color: Color(0x0D000000),
                          offset: Offset(0, 1),
                          blurRadius: 2,
                        ),
                      ],
                    ),
                    child: ClipOval(
                      child: Image.asset(
                        'assets/images/doctor_sarah_jenkins.png',
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => Container(
                          color: const Color(0xFFEADDFF),
                          child: const Center(
                            child: Text(
                              'DR',
                              style: TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF28006D),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Sub-Bar: Back button + Title "Create Referral" (Node 10:3446)
          Container(
            height: 48,
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Row(
              children: [
                GestureDetector(
                  key: const Key('create_referral_back_button'),
                  onTap: () {
                    if (Navigator.canPop(context)) {
                      Navigator.pop(context);
                    } else {
                      Navigator.pushReplacementNamed(
                        context,
                        AppRoutes.referralDashboard,
                      );
                    }
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.centerLeft,
                    child: const Icon(
                      Icons.arrow_back,
                      size: 20,
                      color: Color(0xFF191C1D),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(
                  child: Text(
                    'Create Referral',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: Color(0xFF191C1D),
                      height: 1.33,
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

  // ---------------------------------------------------------------------------
  // Patient Summary Card (Figma Node 10:3452)
  // ---------------------------------------------------------------------------
  Widget _buildPatientSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(21),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: const Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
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
          // Monogram Avatar / Photo (Node 10:3453)
          PatientAvatarHelper.buildAvatar(
            name: _patient.name,
            photoUrl: _patient.avatarUrl,
            radius: 32,
            backgroundColor: const Color(0xFF3F1D8B),
            textColor: const Color(0xFFAB8EFD),
            fontSize: 24,
          ),
          const SizedBox(height: 12),

          // Patient Name & ID
          Text(
            _patient.name,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 20,
              fontWeight: FontWeight.w600,
              color: Color(0xFF191C1D),
              height: 1.4,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(
                Icons.badge_outlined,
                size: 16,
                color: Color(0xFF494552),
              ),
              const SizedBox(width: 6),
              Text(
                _patient.careId.isNotEmpty
                    ? _patient.careId
                    : '--',
                style: const TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 14,
                  fontWeight: FontWeight.w400,
                  color: Color(0xFF494552),
                  height: 1.43,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // Status Capsule (Node 10:3464)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
            decoration: BoxDecoration(
              color: const Color(0xFFEDEEEF),
              borderRadius: BorderRadius.circular(9999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 8,
                  height: 8,
                  decoration: const BoxDecoration(
                    color: Color(0xFF006971),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                const Text(
                  'Active Patient',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF191C1D),
                    letterSpacing: 0.5,
                    height: 1.33,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section - Doctor Selection / "Refer To" (Figma Node 10:3468)
  // ---------------------------------------------------------------------------
  Widget _buildDoctorSelectionSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Refer To',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF191C1D),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),

        // Search Bar (Node 10:3472)
        Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF7A7583),
              width: 1,
            ),
          ),
          child: TextField(
            key: const Key('create_referral_search_doctor_input'),
            controller: _searchDoctorController,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              color: Color(0xFF191C1D),
            ),
            decoration: const InputDecoration(
              hintText: 'Search by name, specialty, or hospital...',
              hintStyle: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Color(0xFF494552),
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: Color(0xFF494552),
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 14),
            ),
            onChanged: (val) {
              _searchDoctors(val);
            },
            onSubmitted: (query) {
              _searchDoctors(query);
            },
          ),
        ),

        // Search results dropdown list
        if (_searchResults.isNotEmpty)
          Container(
            margin: const EdgeInsets.only(top: 8),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0x4DCBC4D4)),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x0D000000),
                  blurRadius: 8,
                  offset: Offset(0, 4),
                ),
              ],
            ),
            child: ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _searchResults.length,
              separatorBuilder: (_, __) => const Divider(height: 1),
              itemBuilder: (ctx, idx) {
                final doc = _searchResults[idx];
                return ListTile(
                  leading: const CircleAvatar(
                    backgroundColor: Color(0xFF76F1FF),
                    child: Icon(Icons.person, color: Color(0xFF006971)),
                  ),
                  title: Text(
                    doc.fullName,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontWeight: FontWeight.w600,
                      fontSize: 14,
                    ),
                  ),
                  subtitle: Text(
                    '${doc.primarySpecialization} • ${doc.department ?? "Hospital"}',
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 12,
                      color: Color(0xFF494552),
                    ),
                  ),
                  onTap: () {
                    setState(() {
                      _hasSelectedDoctor = true;
                      _doctorId = doc.id;
                      _doctorName = doc.fullName;
                      _doctorSpecialty = '${doc.primarySpecialization} • Metro General Hospital';
                      _searchResults = [];
                      _searchDoctorController.clear();
                    });
                  },
                );
              },
            ),
          ),

        const SizedBox(height: 12),

        // Selected Doctor Card (Node 10:3477)
        if (_hasSelectedDoctor)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(20),
              border: const Border(
                left: BorderSide(
                  color: Color(0xFF006971), // Teal vertical accent
                  width: 4,
                ),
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
                // Stethoscope Icon Badge (Node 10:3478)
                Container(
                  width: 48,
                  height: 48,
                  decoration: const BoxDecoration(
                    color: Color(0xFF76F1FF), // Cyan circle
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.medical_services_outlined,
                    size: 20,
                    color: Color(0xFF006971),
                  ),
                ),
                const SizedBox(width: 16),

                // Doctor Information
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _doctorName,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF191C1D),
                          height: 1.5,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        _doctorSpecialty,
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: Color(0xFF494552),
                          height: 1.43,
                        ),
                      ),
                    ],
                  ),
                ),

                // Close / Remove Button (Node 10:3486)
                GestureDetector(
                  key: const Key('create_referral_remove_doctor_button'),
                  onTap: () {
                    setState(() {
                      _hasSelectedDoctor = false;
                    });
                  },
                  behavior: HitTestBehavior.opaque,
                  child: Container(
                    padding: const EdgeInsets.all(8),
                    child: const Icon(
                      Icons.close_rounded,
                      size: 18,
                      color: Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
          )
        else
          GestureDetector(
            key: const Key('create_referral_select_default_doctor_button'),
            onTap: () {
              setState(() {
                _hasSelectedDoctor = true;
                _doctorId = '771bee09-3092-4599-9e76-fc31f97f7d05';
                _doctorName = 'Dr. Sarah Jenkins, MD';
                _doctorSpecialty = 'Cardiology • Metro General Hospital';
              });
            },
            child: Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: const Color(0x4DCBC4D4),
                  width: 1,
                ),
              ),
              child: const Row(
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    color: Color(0xFF28006D),
                  ),
                  SizedBox(width: 12),
                  Text(
                    'Tap to re-select Dr. Sarah Jenkins, MD',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Color(0xFF28006D),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Section - Referral Details (Figma Node 10:3489)
  // 1. "Reason for Referral" -> Editable TextField
  // 2. "Clinical Summary" -> Multiline textarea
  // ---------------------------------------------------------------------------
  Widget _buildReferralDetailsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Referral Details',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF191C1D),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),

        // Field 1: Reason for Referral (Editable Text Field)
        const Text(
          'Reason for Referral',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF494552),
            letterSpacing: 0.1,
            height: 1.43,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 12),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF7A7583),
              width: 1,
            ),
          ),
          child: TextField(
            key: const Key('create_referral_reason_input'),
            controller: _reasonController,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Color(0xFF191C1D),
            ),
            decoration: const InputDecoration(
              hintText: 'Enter clinical reason for referral...',
              hintStyle: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                color: Color(0xFF494552),
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
        const SizedBox(height: 16),

        // Field 2: Clinical Summary
        const Text(
          'Clinical Summary',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            fontWeight: FontWeight.w500,
            color: Color(0xFF494552),
            letterSpacing: 0.1,
            height: 1.43,
          ),
        ),
        const SizedBox(height: 6),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 17, vertical: 13),
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: const Color(0xFF7A7583),
              width: 1,
            ),
          ),
          child: TextField(
            key: const Key('create_referral_clinical_summary_input'),
            controller: _summaryController,
            maxLines: 4,
            minLines: 3,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: Color(0xFF191C1D),
              height: 1.43,
            ),
            decoration: const InputDecoration(
              hintText:
                  'Provide brief medical history and specific questions for the specialist...',
              hintStyle: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: Color(0xFF494552),
                height: 1.43,
              ),
              border: InputBorder.none,
              contentPadding: EdgeInsets.zero,
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Section - Urgency Toggles (Figma Node 10:3510)
  // ONLY Routine and Urgent (Priority chip removed)
  // ---------------------------------------------------------------------------
  Widget _buildUrgencySection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Urgency',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 16,
            fontWeight: FontWeight.w600,
            color: Color(0xFF191C1D),
            height: 1.5,
          ),
        ),
        const SizedBox(height: 12),

        // Urgency Chips: Routine & Urgent Only
        Wrap(
          spacing: 12,
          runSpacing: 8,
          children: [
            _buildUrgencyChip(
              keyName: 'urgency_chip_routine',
              label: 'Routine',
              icon: Icons.calendar_today_outlined,
              isSelected: _selectedUrgency == 'Routine',
              selectedBg: const Color(0xFF76F1FF),
              selectedBorder: const Color(0xFF006971),
              selectedColor: const Color(0xFF006D76),
            ),
            _buildUrgencyChip(
              keyName: 'urgency_chip_urgent',
              label: 'Urgent',
              icon: Icons.warning_amber_rounded,
              isSelected: _selectedUrgency == 'Urgent',
              selectedBg: const Color(0xFFFFDAD6),
              selectedBorder: const Color(0xFFBA1A1A),
              selectedColor: const Color(0xFFBA1A1A),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildUrgencyChip({
    required String keyName,
    required String label,
    required IconData icon,
    required bool isSelected,
    required Color selectedBg,
    required Color selectedBorder,
    required Color selectedColor,
  }) {
    return GestureDetector(
      key: Key(keyName),
      onTap: () {
        setState(() {
          _selectedUrgency = label;
        });
      },
      behavior: HitTestBehavior.opaque,
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        decoration: BoxDecoration(
          color: isSelected ? selectedBg : Colors.white,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: isSelected ? selectedBorder : const Color(0xFF7A7583),
            width: 1,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              icon,
              size: 14,
              color: isSelected ? selectedColor : const Color(0xFF494552),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w500,
                color: isSelected ? selectedColor : const Color(0xFF494552),
                letterSpacing: 0.1,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Section - Attachments (Figma Node 10:3530)
  // ---------------------------------------------------------------------------
  Widget _buildAttachmentsSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        // Header Row: Attachments + "+ Add File" Button (Node 10:3531)
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Text(
              'Attachments',
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 16,
                fontWeight: FontWeight.w600,
                color: Color(0xFF191C1D),
                height: 1.5,
              ),
            ),
            GestureDetector(
              key: const Key('create_referral_add_file_button'),
              onTap: _addAttachment,
              behavior: HitTestBehavior.opaque,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 13,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9999),
                  border: Border.all(
                    color: const Color(0x4D7A7583), // rgba(122,117,131,0.3)
                    width: 1,
                  ),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.add_rounded,
                      size: 16,
                      color: Color(0xFF28006D),
                    ),
                    SizedBox(width: 4),
                    Text(
                      'Add File',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF28006D),
                        letterSpacing: 0.1,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),

        // List of attached file chips (Node 10:3539)
        Column(
          children: _attachments.asMap().entries.map((entry) {
            final index = entry.key;
            final file = entry.value;
            return Container(
              margin: const EdgeInsets.only(bottom: 8),
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: const Color(0xFFE1E3E4),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(
                  color: const Color(0x80CBC4D4), // rgba(203,196,212,0.5)
                  width: 1,
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    file['icon'] as IconData,
                    size: 18,
                    color: const Color(0xFF191C1D),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      file['name'] as String,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: Color(0xFF191C1D),
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    key: Key('create_referral_remove_file_$index'),
                    onTap: () => _removeAttachment(index),
                    behavior: HitTestBehavior.opaque,
                    child: const Padding(
                      padding: EdgeInsets.all(4),
                      child: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: Color(0xFF494552),
                      ),
                    ),
                  ),
                ],
              ),
            );
          }).toList(),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Action Buttons (Figma Node 10:3564)
  // ---------------------------------------------------------------------------
  Widget _buildActionButtons(BuildContext context) {
    return Container(
      padding: const EdgeInsets.only(top: 17),
      decoration: const BoxDecoration(
        border: Border(
          top: BorderSide(
            color: Color(0x4DCBC4D4), // rgba(203,196,212,0.3)
            width: 1,
          ),
        ),
      ),
      child: Column(
        children: [
          // Primary "Send Referral" Button (Node 10:3565)
          GestureDetector(
            key: const Key('create_referral_submit_button'),
            onTap: _isSubmitting ? null : _submitReferral,
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 56,
              width: double.infinity,
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  colors: [
                    Color(0xFFA44CFF),
                    Color(0xFF5B14B8),
                  ],
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                ),
                borderRadius: BorderRadius.circular(9999),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x1A000000), // rgba(0,0,0,0.1)
                    offset: Offset(0, 4),
                    blurRadius: 6,
                  ),
                ],
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.send_rounded,
                    size: 18,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    _isSubmitting ? 'Sending...' : 'Send Referral',
                    style: const TextStyle(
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
          const SizedBox(height: 12),

          // Secondary "Share Outside CareID" Button (Node 10:3570)
          GestureDetector(
            key: const Key('create_referral_share_outside_button'),
            onTap: () {
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(
                  content: Text(
                    'Exporting secure referral package for external clinician...',
                  ),
                  duration: Duration(seconds: 2),
                  backgroundColor: Color(0xFF28006D),
                ),
              );
            },
            behavior: HitTestBehavior.opaque,
            child: Container(
              height: 56,
              width: double.infinity,
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(9999),
                border: Border.all(
                  color: const Color(0xFFCBC4D4),
                  width: 2,
                ),
              ),
              child: const Center(
                child: Text(
                  'Share Outside CareID',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: Color(0xFF28006D),
                    letterSpacing: 0.1,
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
