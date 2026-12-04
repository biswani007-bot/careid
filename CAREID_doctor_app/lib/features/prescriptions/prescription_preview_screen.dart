import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:printing/printing.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/api_models.dart';
import '../../data/services/careid_api_services.dart';

class PrescriptionPreviewScreen extends StatefulWidget {
  final Map<String, dynamic>? prescriptionData;

  const PrescriptionPreviewScreen({super.key, this.prescriptionData});

  @override
  State<PrescriptionPreviewScreen> createState() =>
      _PrescriptionPreviewScreenState();
}

class _PrescriptionPreviewScreenState extends State<PrescriptionPreviewScreen> {
  bool _isLoading = false;
  bool _isActionBusy = false;
  String? _errorMessage;
  String? _loadedPrescriptionId;
  String? _loadedPatientId;
  String? _loadedFamilyMemberId;
  String? _loadedRecipientType;
  bool _hasLoadedOnce = false;

  Map<String, dynamic>? _prescription;
  Map<String, dynamic>? _patientDetail;
  DoctorProfile? _doctorProfile;

  @override
  void initState() {
    super.initState();
    if (widget.prescriptionData != null) {
      _prescription = Map<String, dynamic>.from(widget.prescriptionData!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (widget.prescriptionData != null) return;
    final args = ModalRoute.of(context)?.settings.arguments;
    String? prescriptionId;
    String? patientId;
    String? familyMemberId;
    String? recipientType;
    if (args is Map) {
      prescriptionId = args['prescriptionId']?.toString() ?? args['id']?.toString();
      patientId = args['patientProfileId']?.toString() ??
          args['bookingAccountId']?.toString() ??
          args['patientId']?.toString();
      familyMemberId = args['familyMemberId']?.toString();
      recipientType = args['recipientType']?.toString() ??
          args['clinicalSubjectType']?.toString();
    } else if (args is String && args.isNotEmpty) {
      prescriptionId = args;
    }

    if (!_hasLoadedOnce || _loadedPrescriptionId != prescriptionId) {
      _hasLoadedOnce = true;
      _loadedPrescriptionId = prescriptionId;
      _loadedPatientId = patientId;
      _loadedFamilyMemberId = (familyMemberId != null && familyMemberId.isNotEmpty)
          ? familyMemberId
          : null;
      _loadedRecipientType = recipientType;
      _loadPrescription(
        prescriptionId,
        patientId,
        familyMemberId: _loadedFamilyMemberId,
        recipientType: recipientType,
      );
    }
  }

  Future<void> _loadPrescription(
    String? prescriptionId,
    String? patientId, {
    String? familyMemberId,
    String? recipientType,
  }) async {
    if (prescriptionId == null || prescriptionId.isEmpty) {
      setState(() {
        _isLoading = false;
        _errorMessage = 'No prescription ID was provided.';
      });
      return;
    }

    setState(() {
      _isLoading = true;
      _errorMessage = null;
    });

    try {
      final rx = await PrescriptionService().getPrescriptionById(prescriptionId);
      if (rx.isEmpty) {
        throw Exception('Prescription not found or access denied.');
      }

      final resolvedPatientId =
          rx['bookingAccountId']?.toString() ??
          rx['patientProfileId']?.toString() ??
          patientId;
      final resolvedFamilyMemberId =
          (rx['familyMemberId']?.toString().isNotEmpty == true)
              ? rx['familyMemberId'].toString()
              : familyMemberId;
      final resolvedType =
          (rx['recipientType'] ?? rx['clinicalSubjectType'] ?? recipientType)
              ?.toString()
              .toUpperCase();
      final isFamily = resolvedType == 'FAMILY_MEMBER' ||
          (resolvedFamilyMemberId != null && resolvedFamilyMemberId.isNotEmpty);

      Map<String, dynamic>? patDetail;
      if (isFamily &&
          resolvedFamilyMemberId != null &&
          resolvedFamilyMemberId.isNotEmpty) {
        try {
          patDetail = await DoctorService()
              .getFamilyClinicalSubjectProfile(resolvedFamilyMemberId);
        } catch (_) {}
      } else if (resolvedPatientId != null && resolvedPatientId.isNotEmpty) {
        try {
          patDetail = await DoctorService().getPatientById(resolvedPatientId);
        } catch (_) {}
      }

      DoctorProfile? docProf;
      try {
        docProf = await DoctorService().getMyProfile();
      } catch (_) {}

      if (!mounted) return;
      setState(() {
        _prescription = rx;
        _loadedFamilyMemberId = resolvedFamilyMemberId;
        _loadedRecipientType = isFamily ? 'FAMILY_MEMBER' : 'SELF';
        _patientDetail = (patDetail != null && patDetail.isNotEmpty) ? patDetail : null;
        _doctorProfile = docProf;
        _isLoading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _formatDate(String? raw) {
    if (raw == null || raw.isEmpty) return 'Not recorded';
    return raw.length >= 10 ? raw.substring(0, 10) : raw;
  }

  String _computePatientAgeSex() {
    final pat = _patientDetail;
    if (pat == null) return 'Not recorded';
    final gender = pat['gender']?.toString() ?? '';
    final dobRaw = pat['dateOfBirth']?.toString() ?? '';
    String ageStr = '';
    if (dobRaw.isNotEmpty) {
      final dob = DateTime.tryParse(dobRaw);
      if (dob != null) {
        final now = DateTime.now();
        int age = now.year - dob.year;
        if (now.month < dob.month || (now.month == dob.month && now.day < dob.day)) {
          age--;
        }
        if (age >= 0) ageStr = '$age yrs';
      }
    }
    if (ageStr.isNotEmpty && gender.isNotEmpty) return '$ageStr / $gender';
    if (ageStr.isNotEmpty) return ageStr;
    if (gender.isNotEmpty) return gender;
    return 'Not recorded';
  }

  Future<void> _handleSharePdf() async {
    final id = _prescription?['id']?.toString() ?? _loadedPrescriptionId;
    if (id == null || id.isEmpty) return;
    setState(() => _isActionBusy = true);
    try {
      final bytes = await PrescriptionService().downloadPrescriptionPdfBytes(id);
      if (!mounted) return;
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'prescription-${id.substring(0, id.length >= 8 ? 8 : id.length)}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Share PDF failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handlePrint() async {
    final id = _prescription?['id']?.toString() ?? _loadedPrescriptionId;
    if (id == null || id.isEmpty) return;
    setState(() => _isActionBusy = true);
    try {
      final bytes = await PrescriptionService().downloadPrescriptionPdfBytes(id);
      if (!mounted) return;
      final printed = await Printing.layoutPdf(
        onLayout: (_) async => bytes,
        name: 'Prescription-$id',
      );
      if (!mounted) return;
      if (!printed) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Print cancelled or no printer selected.')),
        );
      }
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Print unavailable: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handleSendToPatient() async {
    final id = _prescription?['id']?.toString() ?? _loadedPrescriptionId;
    if (id == null || id.isEmpty) return;
    setState(() => _isActionBusy = true);
    try {
      final res = await PrescriptionService().sendPrescriptionToPatient(id);
      if (!mounted) return;
      final alreadySent = res['alreadySent'] == true;
      final status = res['deliveryStatus']?.toString() ?? 'SENT';
      final notifId = res['notificationId']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            alreadySent
                ? 'Already sent to patient ($status${notifId.isNotEmpty ? ' • $notifId' : ''})'
                : 'Prescription notification persisted for patient ($status${notifId.isNotEmpty ? ' • $notifId' : ''})',
          ),
          backgroundColor: const Color(0xFF006971),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Send to Patient failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handleSaveToRecords() async {
    final id = _prescription?['id']?.toString() ?? _loadedPrescriptionId;
    if (id == null || id.isEmpty) return;
    setState(() => _isActionBusy = true);
    try {
      final res = await PrescriptionService().savePrescriptionToRecords(id);
      if (!mounted) return;
      final alreadySaved = res['alreadySaved'] == true;
      final recId = res['medicalRecordId']?.toString() ?? '';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            alreadySaved
                ? 'Already saved in patient medical records${recId.isNotEmpty ? ' ($recId)' : ''}'
                : 'Saved to patient medical records${recId.isNotEmpty ? ' ($recId)' : ''}',
          ),
          backgroundColor: const Color(0xFF006971),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Save to Records failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
  }

  Future<void> _handleFinalize() async {
    final id = _prescription?['id']?.toString() ?? _loadedPrescriptionId;
    if (id == null || id.isEmpty) return;
    setState(() => _isActionBusy = true);
    try {
      final updated = await PrescriptionService().finalizePrescription(id);
      if (!mounted) return;
      setState(() {
        if (updated.isNotEmpty) {
          _prescription = updated;
        } else if (_prescription != null) {
          _prescription!['status'] = 'VERIFIED';
          _prescription!['verificationStatus'] = 'VERIFIED';
        }
      });
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Prescription finalized and verified in backend.'),
          backgroundColor: Color(0xFF28006D),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Finalize failed: ${e.toString().replaceFirst('Exception: ', '')}'),
          backgroundColor: const Color(0xFFDC2626),
        ),
      );
    } finally {
      if (mounted) setState(() => _isActionBusy = false);
    }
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
                          'Prescription Preview',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 20,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF28006D),
                            letterSpacing: -0.2,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 48),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.25, -0.97),
            end: Alignment(0.25, 0.97),
            colors: [Color(0xFFFFF7ED), Color(0xFFF5F3FF)],
          ),
        ),
        child: _buildBody(context),
      ),
    );
  }

  Widget _buildBody(BuildContext context) {
    if (_isLoading) {
      return const Center(child: CircularProgressIndicator());
    }

    if (_errorMessage != null || _prescription == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFFCA5A5)),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.error_outline_rounded, size: 42, color: Color(0xFFDC2626)),
                const SizedBox(height: 12),
                Text(
                  'Unable to load prescription',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  _errorMessage ?? 'Prescription data unavailable.',
                  textAlign: TextAlign.center,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13,
                    color: const Color(0xFF494552),
                  ),
                ),
                const SizedBox(height: 16),
                ElevatedButton(
                  onPressed: () => _loadPrescription(
                    _loadedPrescriptionId,
                    _loadedPatientId,
                    familyMemberId: _loadedFamilyMemberId,
                    recipientType: _loadedRecipientType,
                  ),
                  child: const Text('Retry'),
                ),
              ],
            ),
          ),
        ),
      );
    }

    final rx = _prescription!;
    final rxId = rx['id']?.toString() ?? '';
    final hospitalName = rx['facilityName']?.toString() ??
        _doctorProfile?.department ??
        'CareID Clinical Facility';
    final doctorName = rx['prescribedBy']?.toString() ??
        rx['doctorName']?.toString() ??
        _doctorProfile?.fullName ??
        'Attending Physician';
    final doctorSpecialty = rx['providerName']?.toString() ??
        _doctorProfile?.primarySpecialization ??
        '';
    final doctorRegNo = _doctorProfile?.registrationNumber ?? '';

    final pat = _patientDetail;
    final fmId = rx['familyMemberId']?.toString() ?? _loadedFamilyMemberId;
    final subjType = (rx['recipientType'] ??
            rx['clinicalSubjectType'] ??
            _loadedRecipientType ??
            ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF'))
        .toString()
        .toUpperCase();
    final isFamily = subjType == 'FAMILY_MEMBER' || (fmId != null && fmId.isNotEmpty);

    final patFullName = pat?['fullName']?.toString() ??
        [pat?['firstName'], pat?['lastName']]
            .where((e) => e != null && e.toString().isNotEmpty)
            .join(' ');
    final clinicalSubjName = rx['clinicalSubjectName']?.toString().trim() ?? '';
    final rxPatName = rx['patientName']?.toString().trim() ?? '';
    final patientName = clinicalSubjName.isNotEmpty
        ? clinicalSubjName
        : (rxPatName.isNotEmpty ? rxPatName : patFullName);
    final resolvedPatientName = patientName.isNotEmpty
        ? patientName
        : (rx['patientProfileId']?.toString() ?? 'Patient');
    final subjectRelationship =
        rx['clinicalSubjectRelationship']?.toString() ??
        pat?['relationship']?.toString();
    final guardianName =
        rx['guardianName']?.toString() ?? pat?['guardianName']?.toString();
    final patientAgeSex = rx['patientAgeSex']?.toString() ?? _computePatientAgeSex();
    final prescriptionDate = _formatDate(
      rx['reportDate']?.toString() ?? rx['createdAt']?.toString() ?? rx['prescriptionDate']?.toString(),
    );
    final status = rx['status']?.toString() ?? 'ACTIVE';
    final verificationStatus = rx['verificationStatus']?.toString().toUpperCase() ?? '';
    final isVerified = rx['isVerified'] == true ||
        verificationStatus == 'VERIFIED' ||
        status.toUpperCase() == 'VERIFIED';

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildDigitalPrescriptionCard(
            rxId: rxId,
            title: rx['title']?.toString() ?? 'Prescription',
            hospitalName: hospitalName,
            doctorName: doctorName,
            doctorSpecialty: doctorSpecialty,
            doctorRegNo: doctorRegNo,
            patientName: resolvedPatientName,
            isFamilyMember: isFamily,
            relationship: subjectRelationship,
            guardianName: guardianName,
            patientAgeSex: patientAgeSex,
            prescriptionDate: prescriptionDate,
            status: status,
            isVerified: isVerified,
            notes: rx['notes']?.toString(),
            medications: _extractMedications(rx),
          ),
          const SizedBox(height: 24),
          _buildSharingOptions(context),
          const SizedBox(height: 20),
          _buildPrimaryAction(context, isFinalized: isVerified),
          const SizedBox(height: 32),
        ],
      ),
    );
  }

  List<Map<String, String>> _extractMedications(Map<String, dynamic> rx) {
    final rawList = (rx['medications'] as List?) ?? (rx['items'] as List?);
    if (rawList != null && rawList.isNotEmpty) {
      return rawList.whereType<Map>().map((m) {
        final name = (m['name'] ?? m['drugName'] ?? m['medicationName'] ?? 'Medication').toString();
        final dosage = (m['dosage'] ?? '').toString();
        final freq = (m['frequency'] ?? 'As directed').toString();
        final duration = (m['duration'] ?? (m['durationDays'] != null ? '${m['durationDays']} days' : '')).toString();
        final instructions = (m['instructions'] ?? '').toString();
        final route = (m['route'] ?? 'ORAL').toString();
        return {
          'name': '$name $dosage'.trim(),
          'sig': [freq, if (instructions.isNotEmpty) instructions].join(' • '),
          'duration': duration.isNotEmpty ? duration : 'As prescribed',
          'route': route,
        };
      }).toList();
    }

    final desc = rx['description']?.toString() ?? '';
    if (desc.isNotEmpty) {
      return [
        {
          'name': rx['title']?.toString() ?? 'Prescription',
          'sig': desc,
          'duration': 'As prescribed',
          'route': 'ORAL',
        },
      ];
    }
    return [];
  }

  Widget _buildDigitalPrescriptionCard({
    required String rxId,
    required String title,
    required String hospitalName,
    required String doctorName,
    required String doctorSpecialty,
    required String doctorRegNo,
    required String patientName,
    bool isFamilyMember = false,
    String? relationship,
    String? guardianName,
    required String patientAgeSex,
    required String prescriptionDate,
    required String status,
    bool isVerified = false,
    required String? notes,
    required List<Map<String, String>> medications,
  }) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: const Color.fromRGBO(203, 196, 212, 0.35),
          width: 1,
        ),
        boxShadow: const [
          BoxShadow(
            color: Color.fromRGBO(25, 28, 29, 0.08),
            blurRadius: 24,
            offset: Offset(0, 8),
          ),
        ],
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 6,
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.centerLeft,
                end: Alignment.centerRight,
                colors: [Color(0xFF006971), Color(0xFF5B14B8)],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Header
                Container(
                  padding: const EdgeInsets.only(bottom: 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE1E3E4), width: 1),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              hospitalName,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 17,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFF28006D),
                              ),
                            ),
                            if (rxId.isNotEmpty) ...[
                              const SizedBox(height: 4),
                              Text(
                                'Rx ID: ${rxId.length > 13 ? rxId.substring(0, 13) : rxId}',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.end,
                          children: [
                            Text(
                              doctorName,
                              textAlign: TextAlign.right,
                              style: GoogleFonts.plusJakartaSans(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: const Color(0xFF191C1D),
                              ),
                            ),
                            if (doctorSpecialty.isNotEmpty)
                              Text(
                                doctorSpecialty,
                                textAlign: TextAlign.right,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                            if (doctorRegNo.isNotEmpty)
                              Text(
                                'Reg: $doctorRegNo',
                                textAlign: TextAlign.right,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 11,
                                  color: const Color(0xFF494552),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),

                // Patient Data Grid
                Container(
                  padding: const EdgeInsets.symmetric(vertical: 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE1E3E4), width: 1),
                    ),
                  ),
                  child: Column(
                    children: [
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                _buildPatientDataField(
                                  label: isFamilyMember ? 'CLINICAL SUBJECT' : 'PATIENT',
                                  value: patientName,
                                ),
                                if (isFamilyMember) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFE8DDFF),
                                      borderRadius: BorderRadius.circular(9999),
                                    ),
                                    child: Text(
                                      relationship != null && relationship.isNotEmpty
                                          ? 'FAMILY_MEMBER • $relationship'
                                          : 'FAMILY_MEMBER',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w700,
                                        color: const Color(0xFF4B2AAD),
                                      ),
                                    ),
                                  ),
                                  if (guardianName != null && guardianName.isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      'Guardian: $guardianName',
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 11,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                                  ],
                                ],
                              ],
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildPatientDataField(
                              label: 'AGE / SEX',
                              value: patientAgeSex,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Expanded(
                            child: _buildPatientDataField(
                              label: 'DATE',
                              value: prescriptionDate,
                            ),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: _buildPatientDataField(
                              label: 'STATUS',
                              value: status,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Title & Rx Section
                Text(
                  title,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF191C1D),
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.only(bottom: 8),
                  decoration: const BoxDecoration(
                    border: Border(
                      bottom: BorderSide(color: Color(0xFFE1E3E4), width: 1),
                    ),
                  ),
                  child: Row(
                    children: [
                      Text(
                        '℞',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 32,
                          color: const Color(0xFF28006D),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        'Medications (${medications.length})',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 18,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF191C1D),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 14),

                if (medications.isEmpty)
                  Text(
                    'No medication items recorded.',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF7A7583),
                    ),
                  )
                else
                  ...medications.asMap().entries.map((entry) {
                    final idx = entry.key + 1;
                    final m = entry.value;
                    return Padding(
                      padding: const EdgeInsets.only(bottom: 12),
                      child: _buildMedicationCard(
                        name: '$idx. ${m['name']}',
                        sig: m['sig'] ?? 'As directed',
                        duration: m['duration'] ?? 'As prescribed',
                        route: m['route'] ?? 'ORAL',
                      ),
                    );
                  }),

                if (notes != null && notes.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text(
                    'Clinical Notes: $notes',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],

                const SizedBox(height: 16),

                // Authentic Attribution Footer (no fabricated handwritten signature)
                Container(
                  padding: const EdgeInsets.only(top: 16),
                  decoration: const BoxDecoration(
                    border: Border(
                      top: BorderSide(color: Color(0xFFE1E3E4), width: 1),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Prescribed by $doctorName',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF191C1D),
                        ),
                      ),
                      Text(
                        isVerified ? 'Verified' : status,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF006971),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPatientDataField({
    required String label,
    required String value,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF494552),
            letterSpacing: 0.6,
          ),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF191C1D),
          ),
        ),
      ],
    );
  }

  Widget _buildMedicationCard({
    required String name,
    required String sig,
    required String duration,
    required String route,
  }) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: const Color.fromRGBO(203, 196, 212, 0.4),
          width: 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            name,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            sig,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
              height: 1.35,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFFEDEEEF),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  duration,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF191C1D),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: const Color(0xFF76F1FF).withValues(alpha: 0.2),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Text(
                  route,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF006971),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSharingOptions(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Document Actions',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF191C1D),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.picture_as_pdf_outlined,
                label: 'Share PDF',
                onTap: _isActionBusy ? null : _handleSharePdf,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildActionButton(
                icon: Icons.print_outlined,
                label: 'Print',
                onTap: _isActionBusy ? null : _handlePrint,
              ),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: _buildActionButton(
                icon: Icons.send_to_mobile_rounded,
                label: 'Send to Patient',
                onTap: _isActionBusy ? null : _handleSendToPatient,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: _buildActionButton(
                icon: Icons.save_outlined,
                label: 'Save to Records',
                onTap: _isActionBusy ? null : _handleSaveToRecords,
              ),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildActionButton({
    required IconData icon,
    required String label,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.white,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: 88,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 24, color: const Color(0xFF28006D)),
              const SizedBox(height: 8),
              Text(
                label,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: const Color(0xFF191C1D),
                  letterSpacing: 0.1,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildPrimaryAction(BuildContext context, {required bool isFinalized}) {
    return Align(
      alignment: Alignment.centerRight,
      child: Container(
        height: 44,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(9999),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: isFinalized
                ? const [Color(0xFF6B7280), Color(0xFF4B5563)]
                : const [Color(0xFFA44CFF), Color(0xFF5B14B8)],
          ),
        ),
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            borderRadius: BorderRadius.circular(9999),
            onTap: (isFinalized || _isActionBusy) ? null : _handleFinalize,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 22),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isFinalized ? Icons.verified_outlined : Icons.edit_outlined,
                    size: 16,
                    color: Colors.white,
                  ),
                  const SizedBox(width: 8),
                  Text(
                    isFinalized ? 'Finalized & Verified' : 'Finalize & Sign',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      color: Colors.white,
                      letterSpacing: 0.1,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
