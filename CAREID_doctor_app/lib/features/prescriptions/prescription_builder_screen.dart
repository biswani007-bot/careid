import 'dart:math' as math;
import 'package:flutter/material.dart';
import '../../core/routes/app_routes.dart';
import '../../core/widgets/patient_avatar_helper.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart';
import '../../data/services/careid_api_services.dart';
import 'prescription_draft_key.dart';

/// Prescription Item data model representing a prescribed medication.
class PrescriptionItem {
  final String id;
  final String medicineName;
  final String dosage;
  final String form;
  final String frequency;
  final String duration;
  final String route;
  final String instructions;

  const PrescriptionItem({
    required this.id,
    required this.medicineName,
    required this.dosage,
    this.form = 'Tablet',
    required this.frequency,
    required this.duration,
    required this.route,
    required this.instructions,
  });

  int get durationDays {
    final match = RegExp(r'\d+').firstMatch(duration);
    if (match != null) {
      final parsed = int.tryParse(match.group(0)!);
      if (parsed != null && parsed > 0) return parsed;
    }
    return 7;
  }

  String get normalizedRoute {
    final upper = route.toUpperCase();
    if (upper.contains('IV') || upper.contains('INTRAVENOUS')) return 'IV';
    if (upper.contains('IM') || upper.contains('INTRAMUSCULAR')) return 'IM';
    if (upper.contains('SC') || upper.contains('SUBCUTANEOUS')) return 'SC';
    if (upper.contains('SL') || upper.contains('SUBLINGUAL')) return 'SL';
    if (upper.contains('TOPICAL')) return 'TOPICAL';
    if (upper.contains('INHAL')) return 'INHALATION';
    return 'ORAL';
  }

  Map<String, dynamic> toApiItem() {
    return {
      'drugName': medicineName,
      'dosage': dosage,
      'form': form,
      'route': normalizedRoute,
      'frequency': frequency,
      'durationDays': durationDays,
      'instructions': instructions,
    };
  }

  PrescriptionItem copyWith({
    String? id,
    String? medicineName,
    String? dosage,
    String? form,
    String? frequency,
    String? duration,
    String? route,
    String? instructions,
  }) {
    return PrescriptionItem(
      id: id ?? this.id,
      medicineName: medicineName ?? this.medicineName,
      dosage: dosage ?? this.dosage,
      form: form ?? this.form,
      frequency: frequency ?? this.frequency,
      duration: duration ?? this.duration,
      route: route ?? this.route,
      instructions: instructions ?? this.instructions,
    );
  }
}

/// Prescription Builder — Real Visit & Clinical Subject Integration (F12, F14).
class PrescriptionBuilderScreen extends StatefulWidget {
  final dynamic routeArgsOverride;

  const PrescriptionBuilderScreen({super.key, this.routeArgsOverride});

  @override
  State<PrescriptionBuilderScreen> createState() =>
      _PrescriptionBuilderScreenState();
}

class _PrescriptionBuilderScreenState extends State<PrescriptionBuilderScreen> {
  // Form input controllers (always start empty; never pre-filled with demo meds)
  final TextEditingController _searchController = TextEditingController();
  final TextEditingController _medicineNameController = TextEditingController();
  final TextEditingController _dosageController = TextEditingController();
  final TextEditingController _frequencyController = TextEditingController(
    text: 'Once Daily (OD)',
  );
  final TextEditingController _durationController = TextEditingController();
  final TextEditingController _routeController = TextEditingController(
    text: 'Oral (PO)',
  );
  final TextEditingController _instructionsController = TextEditingController();
  final TextEditingController _chiefComplaintController = TextEditingController();
  final TextEditingController _symptomsController = TextEditingController();
  final TextEditingController _diagnosisController = TextEditingController();
  final TextEditingController _additionalDiagnosisController = TextEditingController();
  final TextEditingController _clinicalFindingsController = TextEditingController();
  final TextEditingController _medicalAdviceController = TextEditingController();
  final TextEditingController _followUpController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  final TextEditingController _assessedAllergyController = TextEditingController();
  final TextEditingController _assessedMedsController = TextEditingController();

  String? _allergyStatus;
  String? _medicationHistoryStatus;

  final List<PrescriptionItem> _prescriptionItems = [];

  bool _initialized = false;
  bool _isHydrating = false;
  bool _isCheckingInteractions = false;
  String? _loadedSubjectKey;

  Patient? _patient;
  String? _appointmentId;
  String? _encounterId;
  String? _doctorId;
  String _bookingAccountId = '';
  String _clinicalSubjectType = 'SELF';
  String _clinicalSubjectId = '';
  String? _familyMemberId;
  String? _facilityName;
  String _consultationDate = DateTime.now().toIso8601String().split('T').first;
  late String _idempotencyKey;
  final _draftKey = PrescriptionDraftKey();

  Map<String, dynamic> _latestVitals = {};
  DrugInteractionCheckResponse? _interactionResponse;

  static const List<String> _frequencyOptions = [
    'Once Daily (OD)',
    'Twice Daily (BID)',
    'Three Times Daily (TID)',
    'Four Times Daily (QID)',
    'Every 8 Hours (q8h)',
    'As Needed (PRN)',
  ];

  static const List<String> _routeOptions = [
    'Oral (PO)',
    'Sublingual (SL)',
    'Intravenous (IV)',
    'Intramuscular (IM)',
    'Subcutaneous (SC)',
    'Topical',
    'Inhalation',
  ];

  static String _newIdempotencyKey() {
    final rand = math.Random.secure().nextInt(1 << 30).toRadixString(16);
    return 'rx_${DateTime.now().microsecondsSinceEpoch}_$rand';
  }

  @override
  void initState() {
    super.initState();
    _idempotencyKey = _newIdempotencyKey();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final rawArgs =
        widget.routeArgsOverride ?? ModalRoute.of(context)?.settings.arguments;
    if (!_initialized) {
      _initialized = true;
      _applyRouteArgs(rawArgs);
    }
  }

  void _applyRouteArgs(dynamic rawArgs) {
    Patient? pat;
    String? apptId;
    String? encId;
    String? docId;
    String bookingId = '';
    String subjType = 'SELF';
    String subjId = '';
    String? fmId;
    String diag = '';
    String? facName;

    if (rawArgs is Patient) {
      pat = rawArgs;
      bookingId = rawArgs.resolvedBookingAccountId;
      fmId = rawArgs.familyMemberId;
      subjType = rawArgs.clinicalSubjectType.toUpperCase();
      subjId = rawArgs.resolvedSubjectId;
    } else if (rawArgs is Map) {
      if (rawArgs['patient'] is Patient) {
        pat = rawArgs['patient'] as Patient;
      }
      apptId = rawArgs['appointmentId']?.toString();
      encId = rawArgs['encounterId']?.toString();
      docId = rawArgs['doctorId']?.toString();
      fmId = rawArgs['familyMemberId']?.toString() ?? pat?.familyMemberId;
      final rawSubjType = rawArgs['clinicalSubjectType']?.toString() ??
          rawArgs['recipientType']?.toString() ??
          pat?.clinicalSubjectType;
      subjType = rawSubjType?.toUpperCase() ?? ((fmId != null && fmId.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF');
      bookingId = (rawArgs['bookingAccountId'] ??
              rawArgs['patientProfileId'] ??
              pat?.resolvedBookingAccountId ??
              '')
          .toString();
      subjId = (rawArgs['clinicalSubjectId'] ??
              (subjType == 'FAMILY_MEMBER' ? fmId : bookingId) ??
              pat?.resolvedSubjectId ??
              '')
          .toString();
      diag = (rawArgs['diagnosis'] ?? '').toString();
      facName = rawArgs['facilityName']?.toString();
      final rawDate = rawArgs['consultationDate']?.toString();
      if (rawDate != null && rawDate.isNotEmpty) {
        _consultationDate = rawDate.split('T').first;
      }
      if (rawArgs['chiefComplaint'] is String) {
        _chiefComplaintController.text = rawArgs['chiefComplaint'] as String;
      }
      if (rawArgs['symptoms'] is String) {
        _symptomsController.text = rawArgs['symptoms'] as String;
      }
      if (rawArgs['clinicalFindings'] is String) {
        _clinicalFindingsController.text = rawArgs['clinicalFindings'] as String;
      }
      if (rawArgs['medicalAdvice'] is String) {
        _medicalAdviceController.text = rawArgs['medicalAdvice'] as String;
      }
      if (rawArgs['followUpInstructions'] is String) {
        _followUpController.text = rawArgs['followUpInstructions'] as String;
      }
      if (rawArgs['idempotencyKey'] is String &&
          (rawArgs['idempotencyKey'] as String).isNotEmpty) {
        _idempotencyKey = rawArgs['idempotencyKey'] as String;
      }

      if (pat == null && (bookingId.isNotEmpty || (fmId != null && fmId.isNotEmpty))) {
        final name = (rawArgs['clinicalSubjectName'] ??
                rawArgs['patientName'] ??
                'CareID Patient')
            .toString();
        pat = Patient(
          id: subjId.isNotEmpty ? subjId : bookingId,
          name: name,
          age: 0,
          gender: 'Not Specified',
          bloodGroup: '',
          careId: '',
          clinicalSubjectType: subjType,
          clinicalSubjectId: subjId.isNotEmpty ? subjId : bookingId,
          familyMemberId: (fmId != null && fmId.isNotEmpty) ? fmId : null,
          bookingAccountId: bookingId.isNotEmpty ? bookingId : null,
        );
      }

      final repeatItems = rawArgs['repeatItems'] ?? rawArgs['items'];
      if (repeatItems is List) {
        for (final it in repeatItems) {
          if (it is PrescriptionItem) {
            _prescriptionItems.add(it);
          } else if (it is Map) {
            final dDays = it['durationDays'];
            final durStr = it['duration']?.toString() ??
                (dDays != null ? '$dDays Days' : '7 Days');
            _prescriptionItems.add(
              PrescriptionItem(
                id: 'rx_repeat_${_prescriptionItems.length + 1}',
                medicineName:
                    (it['drugName'] ?? it['name'] ?? it['medicineName'] ?? '')
                        .toString(),
                dosage: (it['dosage'] ?? '').toString(),
                form: (it['form'] ?? 'Tablet').toString(),
                frequency: (it['frequency'] ?? 'Once Daily (OD)').toString(),
                duration: durStr,
                route: (it['route'] ?? 'Oral (PO)').toString(),
                instructions: (it['instructions'] ?? '').toString(),
              ),
            );
          }
        }
      }
    }

    _patient = pat;
    _appointmentId = (apptId != null && apptId.isNotEmpty) ? apptId : null;
    _encounterId = (encId != null && encId.isNotEmpty) ? encId : null;
    _doctorId = (docId != null && docId.isNotEmpty) ? docId : null;
    _bookingAccountId = bookingId;
    _clinicalSubjectType = subjType;
    _clinicalSubjectId = subjId;
    _familyMemberId = (fmId != null && fmId.isNotEmpty) ? fmId : null;
    _facilityName = facName;
    if (diag.isNotEmpty) {
      _diagnosisController.text = diag;
    }

    final nextKey = '$_clinicalSubjectType:$_bookingAccountId:${_familyMemberId ?? 'SELF'}';
    if ((_bookingAccountId.isNotEmpty || _familyMemberId != null) &&
        _loadedSubjectKey != nextKey) {
      _loadedSubjectKey = nextKey;
      _hydrateSubjectDetails();
    }
  }

  Future<void> _hydrateSubjectDetails() async {
    setState(() {
      _isHydrating = true;
      _latestVitals = {};
    });

    try {
      final docService = DoctorService();
      Map<String, dynamic> profileMap = {};
      List<Map<String, dynamic>> vitalsList = [];

      if (_clinicalSubjectType == 'FAMILY_MEMBER' &&
          _familyMemberId != null &&
          _familyMemberId!.isNotEmpty) {
        final results = await Future.wait([
          docService
              .getFamilyClinicalSubjectProfile(_familyMemberId!)
              .catchError((_) => <String, dynamic>{}),
          docService
              .getFamilyClinicalSubjectVitals(_familyMemberId!)
              .catchError((_) => <Map<String, dynamic>>[]),
        ]);
        profileMap = results[0] as Map<String, dynamic>;
        vitalsList = results[1] as List<Map<String, dynamic>>;
      } else if (_clinicalSubjectType == 'SELF' && _familyMemberId == null && _bookingAccountId.isNotEmpty && _clinicalSubjectId == _bookingAccountId) {
        final results = await Future.wait([
          docService
              .getPatientById(_bookingAccountId)
              .catchError((_) => <String, dynamic>{}),
          docService
              .getPatientVitals(_bookingAccountId)
              .catchError((_) => <Map<String, dynamic>>[]),
        ]);
        profileMap = results[0] as Map<String, dynamic>;
        vitalsList = results[1] as List<Map<String, dynamic>>;
      }

      if (!mounted) return;

      if (profileMap.isNotEmpty && _patient != null) {
        final rawAllergies =
            profileMap['allergies'] ?? profileMap['knownAllergies'];
        final rawConds = profileMap['chronicConditions'];
        final parsedAllergies = rawAllergies is List
            ? rawAllergies
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : _patient!.allergies;
        final parsedConds = rawConds is List
            ? rawConds
                .map((e) => e.toString().trim())
                .where((e) => e.isNotEmpty)
                .toList()
            : _patient!.chronicConditions;
        final fullName = (profileMap['fullName'] ??
                '${profileMap['firstName'] ?? ''} ${profileMap['lastName'] ?? ''}')
            .toString()
            .trim();
        final careId = (profileMap['careIdNumber'] ??
                profileMap['patientNumber'] ??
                profileMap['mrn'] ??
                '')
            .toString()
            .trim();
        final guardianName = (profileMap['guardianName'] ??
                (profileMap['guardian'] is Map
                    ? profileMap['guardian']['fullName']
                    : null))
            ?.toString()
            .trim();
        final relationship = profileMap['relationship']?.toString().trim();

        _patient = _patient!.copyWith(
          name: fullName.isNotEmpty ? fullName : _patient!.name,
          careId: careId.isNotEmpty ? careId : _patient!.careId,
          allergies: parsedAllergies,
          chronicConditions: parsedConds,
          avatarUrl:
              profileMap['photoUrl']?.toString() ?? _patient!.avatarUrl,
          guardianName: (guardianName != null && guardianName.isNotEmpty)
              ? guardianName
              : _patient!.guardianName,
          relationship: (relationship != null && relationship.isNotEmpty)
              ? relationship
              : _patient!.relationship,
        );
        if (_diagnosisController.text.trim().isEmpty && parsedConds.isNotEmpty) {
          _diagnosisController.text = parsedConds.first;
        }
      }

      setState(() {
        _latestVitals = vitalsList.isNotEmpty ? vitalsList.first : {};
        _isHydrating = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isHydrating = false;
      });
    }
  }

  @override
  void dispose() {
    _searchController.dispose();
    _medicineNameController.dispose();
    _dosageController.dispose();
    _frequencyController.dispose();
    _durationController.dispose();
    _routeController.dispose();
    _instructionsController.dispose();
    _chiefComplaintController.dispose();
    _symptomsController.dispose();
    _diagnosisController.dispose();
    _additionalDiagnosisController.dispose();
    _clinicalFindingsController.dispose();
    _medicalAdviceController.dispose();
    _followUpController.dispose();
    _notesController.dispose();
    _assessedAllergyController.dispose();
    _assessedMedsController.dispose();
    super.dispose();
  }

  void _addMedicationToOrder() {
    final name = _medicineNameController.text.trim();
    if (name.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter a medicine name.'),
          duration: Duration(seconds: 2),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    setState(() {
      _prescriptionItems.add(
        PrescriptionItem(
          id: 'rx_${DateTime.now().millisecondsSinceEpoch}_${_prescriptionItems.length}',
          medicineName: name,
          dosage: _dosageController.text.trim().isEmpty
              ? 'Standard'
              : _dosageController.text.trim(),
          frequency: _frequencyController.text,
          duration: _durationController.text.trim().isEmpty
              ? '7 Days'
              : _durationController.text.trim(),
          route: _routeController.text,
          instructions: _instructionsController.text.trim().isEmpty
              ? 'As directed by physician.'
              : _instructionsController.text.trim(),
        ),
      );
      _interactionResponse = null;
      _medicineNameController.clear();
      _dosageController.clear();
      _durationController.clear();
      _instructionsController.clear();
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$name added to prescription order.'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF5B14B8),
      ),
    );
  }

  void _removeMedication(int index) {
    final removed = _prescriptionItems[index];
    setState(() {
      _prescriptionItems.removeAt(index);
      _interactionResponse = null;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('${removed.medicineName} removed.'),
        duration: const Duration(seconds: 2),
        backgroundColor: const Color(0xFF494552),
        action: SnackBarAction(
          label: 'UNDO',
          textColor: const Color(0xFF76F1FF),
          onPressed: () {
            setState(() {
              _prescriptionItems.insert(index, removed);
            });
          },
        ),
      ),
    );
  }

  void _editMedication(int index) {
    final item = _prescriptionItems[index];
    setState(() {
      _medicineNameController.text = item.medicineName;
      _dosageController.text = item.dosage;
      _frequencyController.text = item.frequency;
      _durationController.text = item.duration;
      _routeController.text = item.route;
      _instructionsController.text = item.instructions;
    });

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Loaded ${item.medicineName} into form for editing.'),
        duration: const Duration(seconds: 1),
        backgroundColor: const Color(0xFF28006D),
      ),
    );
  }

  Map<String, dynamic> _buildDraftPayload({required String status}) {
    final itemsPayload = _prescriptionItems.map((e) => e.toApiItem()).toList();
    final diagnosis = _diagnosisController.text.trim();
    final notes = _notesController.text.trim();
    final payload = <String, dynamic>{
      if (_appointmentId != null) 'appointmentId': _appointmentId,
      if (_encounterId != null) 'encounterId': _encounterId,
      'recipientType': _clinicalSubjectType,
      if (_familyMemberId != null) 'familyMemberId': _familyMemberId,
      'clinicalSubjectType': _clinicalSubjectType,
      'clinicalSubjectId': _clinicalSubjectId.isNotEmpty
          ? _clinicalSubjectId
          : (_familyMemberId ?? _bookingAccountId),
      'bookingAccountId': _bookingAccountId,
      'title': diagnosis.isNotEmpty ? 'Rx: $diagnosis' : 'Clinical Prescription',
      if (diagnosis.isNotEmpty) 'diagnosis': diagnosis,
      if (notes.isNotEmpty) 'notes': notes,
      if (_facilityName != null && _facilityName!.isNotEmpty)
        'facilityName': _facilityName,
      'status': status,
      'items': itemsPayload,
    };
    if (status == 'DRAFT') {
      payload['idempotencyKey'] = _draftKey.forPayload(
        payload, _idempotencyKey, _newIdempotencyKey,
      );
    } else {
      payload['idempotencyKey'] = _idempotencyKey;
    }
    return payload;
  }

  Future<bool> _ensureBookingProfile() async {
    if (_clinicalSubjectType == 'FAMILY_MEMBER' &&
        (_familyMemberId == null || _familyMemberId!.isEmpty || _clinicalSubjectId != _familyMemberId || _bookingAccountId == _familyMemberId)) {
      return false;
    }
    if (_clinicalSubjectType == 'SELF' && (_familyMemberId != null || (_bookingAccountId.isNotEmpty && _clinicalSubjectId != _bookingAccountId))) return false;
    if (!['SELF', 'FAMILY_MEMBER'].contains(_clinicalSubjectType)) return false;
    if (_bookingAccountId.isNotEmpty && _bookingAccountId != _familyMemberId) return true;
    if (_appointmentId == null || _appointmentId!.isEmpty) return false;
    try {
      final appointment = await AppointmentService().getAppointmentById(_appointmentId!);
      final booking = appointment.patientProfileId;
      final type = appointment.clinicalSubjectType ?? appointment.recipientType;
      final member = appointment.familyMemberId;
      if (booking == null || booking.isEmpty || type != _clinicalSubjectType ||
          (type == 'FAMILY_MEMBER' && (member == null || member != _familyMemberId)) ||
          (type == 'SELF' && (member != null || _familyMemberId != null))) {
        return false;
      }
      final subject = member ?? booking;
      if (_clinicalSubjectId.isNotEmpty && _clinicalSubjectId != subject) return false;
      if (!mounted) return false;
      setState(() { _bookingAccountId = booking; _clinicalSubjectId = subject; });
      return true;
    } catch (_) { return false; }
  }

  Future<void> _handleReviewInteractions() async {
    if (_isCheckingInteractions || _patient == null) return;
    if (_chiefComplaintController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the Chief Complaint before reviewing.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    if (_symptomsController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter observed Symptoms before reviewing.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    if (_diagnosisController.text.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please enter the Primary Diagnosis before reviewing.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }
    if (_prescriptionItems.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Add at least one medication before reviewing.'),
          backgroundColor: Color(0xFFBA1A1A),
        ),
      );
      return;
    }

    if (!await _ensureBookingProfile()) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Clinical subject could not be resolved. Reopen the authorized appointment.')));
      return;
    }
    if (!mounted) return;
    setState(() => _isCheckingInteractions = true);
    DrugInteractionCheckResponse? checkResult;
    final effectiveAllergyStatus = _allergyStatus ??
        (_patient!.allergies.isNotEmpty ? 'ASSESSED_PRESENT' : null);
    final assessedAllergiesList = effectiveAllergyStatus == 'ASSESSED_PRESENT'
        ? _assessedAllergyController.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];
    final assessedMedsList = _medicationHistoryStatus == 'ASSESSED_PRESENT'
        ? _assessedMedsController.text
            .split(',')
            .map((e) => e.trim())
            .where((e) => e.isNotEmpty)
            .toList()
        : const <String>[];

    try {
      checkResult = await InteractionService().checkInteractions(
        patientProfileId:
            _bookingAccountId.isNotEmpty ? _bookingAccountId : null,
        familyMemberId: _familyMemberId,
        recipientType: _clinicalSubjectType,
        clinicalSubjectId: _clinicalSubjectId.isNotEmpty ? _clinicalSubjectId : (_familyMemberId ?? _bookingAccountId),
        appointmentId: _appointmentId,
        encounterId: _encounterId,
        allergyStatus: effectiveAllergyStatus,
        assessedAllergies: assessedAllergiesList,
        medicationHistoryStatus: _medicationHistoryStatus,
        assessedCurrentMedications: assessedMedsList,
        medications: _prescriptionItems.map((e) => e.toApiItem()).toList(),
      );
      if (!mounted) return;
      setState(() {
        _interactionResponse = checkResult;
      });
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Interaction check failed: ${e.toString().replaceFirst('Exception: ', '')}',
          ),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
      setState(() => _isCheckingInteractions = false);
      return;
    }

    setState(() => _isCheckingInteractions = false);

    await Navigator.pushNamed(
      context,
      AppRoutes.drugInteractionReview,
      arguments: {
        'items': List<PrescriptionItem>.from(_prescriptionItems),
        'interactionResult': checkResult,
        'appointmentId': _appointmentId,
        'encounterId': _encounterId,
        'doctorId': _doctorId,
        'bookingAccountId': _bookingAccountId,
        'clinicalSubjectType': _clinicalSubjectType,
        'clinicalSubjectId': _clinicalSubjectId,
        'familyMemberId': _familyMemberId,
        'patient': _patient,
        'chiefComplaint': _chiefComplaintController.text.trim(),
        'symptoms': _symptomsController.text.trim(),
        'diagnosis': _diagnosisController.text.trim(),
        'additionalDiagnosis': _additionalDiagnosisController.text.trim(),
        'clinicalFindings': _clinicalFindingsController.text.trim(),
        'medicalAdvice': _medicalAdviceController.text.trim(),
        'followUpInstructions': _followUpController.text.trim(),
        'notes': _notesController.text.trim(),
        'consultationDate': _consultationDate,
        'facilityName': _facilityName,
        'idempotencyKey': _idempotencyKey,
        if (effectiveAllergyStatus != null) 'allergyStatus': effectiveAllergyStatus,
        if (assessedAllergiesList.isNotEmpty) 'assessedAllergies': assessedAllergiesList,
        if (_medicationHistoryStatus != null) 'medicationHistoryStatus': _medicationHistoryStatus,
        if (assessedMedsList.isNotEmpty) 'assessedCurrentMedications': assessedMedsList,
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final patient = _patient;

    return Scaffold(
      backgroundColor: const Color(0xFFFFF7ED),
      resizeToAvoidBottomInset: true,
      bottomNavigationBar: patient != null ? _buildBottomActionsBar(context) : null,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.85, -0.22),
            end: Alignment(0.85, 0.22),
            stops: [0.0, 0.50],
            colors: [
              Color(0xFFFFF7ED),
              Color(0xFFF5F3FF),
            ],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildTopAppBar(context),
              Expanded(
                child: patient == null
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.person_off_outlined,
                                size: 48,
                                color: Color(0xFF7A7583),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'No patient selected for prescription.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: Color(0xFF191C1D),
                                ),
                              ),
                              const SizedBox(height: 16),
                              ElevatedButton(
                                onPressed: () =>
                                    Navigator.of(context).maybePop(),
                                child: const Text('Go Back'),
                              ),
                            ],
                          ),
                        ),
                      )
                    : SingleChildScrollView(
                        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
                        physics: const BouncingScrollPhysics(),
                        padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            _buildPageHeader(),
                            const SizedBox(height: 14),
                            if (_isHydrating)
                              const Padding(
                                padding: EdgeInsets.only(bottom: 10),
                                child: LinearProgressIndicator(minHeight: 2),
                              ),
                            _buildPatientSummaryCard(patient),
                            const SizedBox(height: 12),
                            _buildClinicalDecisionSupportWidget(),
                            const SizedBox(height: 12),
                            _buildClinicalAssessmentSection(),
                            const SizedBox(height: 12),
                            _buildSearchAndAddSection(),
                            const SizedBox(height: 12),
                            _buildCurrentPrescriptionList(),
                            const SizedBox(height: 12),
                            _buildAdviceAndFollowUpSection(),
                            const SizedBox(height: 12),
                            _buildInteractionAlertIndicator(),
                            const SizedBox(height: 8),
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

  // ---------------------------------------------------------------------------
  // TopAppBar (Figma Node 10:4593, 10:4594)
  // Height 64px, background #F8F9FA, CareID Logo Center, Back & Bell Right
  // ---------------------------------------------------------------------------
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, 1),
            blurRadius: 1,
          ),
        ],
      ),
      child: Stack(
        alignment: Alignment.center,
        children: [
          // Left: Button - Back (Node 10:4595)
          Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              key: const Key('prescription_builder_back_button'),
              onTap: () => Navigator.of(context).maybePop(),
              borderRadius: BorderRadius.circular(9999),
              child: Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: const BoxDecoration(shape: BoxShape.circle),
                child: const Icon(
                  Icons.arrow_back_rounded,
                  size: 20,
                  color: Color(0xFF191C1D),
                ),
              ),
            ),
          ),

          // Center: Heading 1 / CareID Logo (Node 10:4598, 10:4599)
          Center(
            child: Image.asset(
              'assets/images/careid_logo_cropped.png',
              height: 22,
              fit: BoxFit.contain,
              errorBuilder: (_, _, _) => Image.asset(
                'assets/images/careid_appbar_clean.png',
                height: 22,
                fit: BoxFit.contain,
                errorBuilder: (_, _, _) => const Text(
                  'CareID',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    letterSpacing: -0.5,
                    color: Color(0xFF5B14B8),
                  ),
                ),
              ),
            ),
          ),

          // Right: Button - Notifications (Node 10:4600)
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              key: const Key('prescription_builder_notifications_button'),
              onTap: () {
                Navigator.pushNamed(context, AppRoutes.notificationCenter);
              },
              borderRadius: BorderRadius.circular(9999),
              child: SizedBox(
                width: 32,
                height: 36,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    const Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                      color: Color(0xFF494552),
                    ),
                    Positioned(
                      right: 8,
                      top: 8,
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
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Page Header (Figma Node 10:4442 - 10:4447)
  // Title: "Prescription Builder" (Gradient A44CFF -> 5B14B8, 32px Bold)
  // Subtitle: "Drafting new medication order" (14px Regular #494552)
  // ---------------------------------------------------------------------------
  Widget _buildPageHeader() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ShaderMask(
          blendMode: BlendMode.srcIn,
          shaderCallback: (bounds) => const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
          ).createShader(bounds),
          child: const Text(
            'Prescription Builder',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 26,
              fontWeight: FontWeight.w700,
              height: 32 / 26,
            ),
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'Drafting new medication order',
          style: TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Color(0xFF494552),
            height: 20 / 14,
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Patient Summary Card (Figma Node 10:4450 - 10:4483)
  // White card, 20px radius, 1px border #E1E3E4, 21px padding, top-right purple ornament
  // ---------------------------------------------------------------------------
  Widget _buildPatientSummaryCard(Patient patient) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000), // rgba(0,0,0,0.05)
            offset: Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: Stack(
        children: [
          // Top-right purple corner decorative arc (Node 10:4451)
          Positioned(
            right: 0,
            top: 0,
            child: Container(
              width: 128,
              height: 128,
              decoration: const BoxDecoration(
                color: Color(0x1A3F1D8B), // #3f1d8b opacity 10%
                borderRadius: BorderRadius.only(
                  bottomLeft: Radius.circular(9999),
                ),
              ),
            ),
          ),

          // Card Content
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Patient Header: Avatar, Name & ID (Node 10:4452)
                Row(
                  children: [
                    PatientAvatarHelper.buildAvatar(
                      name: patient.name,
                      photoUrl: patient.avatarUrl,
                      radius: 28,
                    ),
                    const SizedBox(width: 16),

                    // Name & ID
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                patient.name.isNotEmpty
                                    ? patient.name
                                    : 'CareID Patient',
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 20,
                                  fontWeight: FontWeight.w700,
                                  color: Color(0xFF191C1D),
                                  height: 28 / 20,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: patient.isFamilyMember
                                      ? const Color(0xFFE8DDFF)
                                      : const Color(0xFFE0F7FA),
                                  borderRadius: BorderRadius.circular(9999),
                                ),
                                child: Text(
                                  patient.isFamilyMember
                                      ? 'FAMILY_MEMBER'
                                      : 'SELF',
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: patient.isFamilyMember
                                        ? const Color(0xFF4B2AAD)
                                        : const Color(0xFF006971),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Row(
                            children: [
                              const Icon(
                                Icons.badge_outlined,
                                size: 14,
                                color: Color(0xFF494552),
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  patient.careId.isNotEmpty
                                      ? patient.careId
                                      : patient.resolvedSubjectId,
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    color: Color(0xFF494552),
                                    height: 20 / 14,
                                  ),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          if (patient.isFamilyMember &&
                              patient.guardianName != null &&
                              patient.guardianName!.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              'Booked / Managed by ${patient.guardianName}',
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 12,
                                color: Color(0xFF494552),
                              ),
                            ),
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 17),

                const Divider(
                  height: 1,
                  thickness: 1,
                  color: Color(0xFFE1E3E4),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 16,
                  runSpacing: 4,
                  children: [
                    if (patient.age > 0)
                      Text(
                        'Age: ${patient.age} yrs',
                        style: const TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 13,
                          color: Color(0xFF494552),
                        ),
                      ),
                    Text(
                      'Date: $_consultationDate',
                      style: const TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 13,
                        color: Color(0xFF494552),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),

                // KNOWN ALLERGIES (subject-scoped)
                const Text(
                  'KNOWN ALLERGIES',
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 12,
                    fontWeight: FontWeight.w400,
                    color: Color(0xFF494552),
                    letterSpacing: 0.6,
                    height: 16 / 12,
                  ),
                ),
                const SizedBox(height: 8),
                if (patient.allergies.isEmpty) ...[
                  const Text(
                    'No prior allergy records on file. Confirm for this visit:',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 13,
                      color: Color(0xFF494552),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      ChoiceChip(
                        key: const Key('builder_allergy_nkda_chip'),
                        label: const Text('No Known Allergies'),
                        selected: _allergyStatus == 'ASSESSED_NONE',
                        onSelected: (_) => setState(() => _allergyStatus = 'ASSESSED_NONE'),
                      ),
                      ChoiceChip(
                        key: const Key('builder_allergy_present_chip'),
                        label: const Text('Document Allergy'),
                        selected: _allergyStatus == 'ASSESSED_PRESENT',
                        onSelected: (_) => setState(() => _allergyStatus = 'ASSESSED_PRESENT'),
                      ),
                      ChoiceChip(
                        key: const Key('builder_allergy_unknown_chip'),
                        label: const Text('Unknown'),
                        selected: _allergyStatus == 'UNKNOWN',
                        onSelected: (_) => setState(() => _allergyStatus = 'UNKNOWN'),
                      ),
                    ],
                  ),
                  if (_allergyStatus == 'ASSESSED_PRESENT') ...[
                    const SizedBox(height: 8),
                    _buildFloatingInputField(
                      key: const Key('builder_allergy_input'),
                      label: 'Allergies (comma-separated)',
                      controller: _assessedAllergyController,
                    ),
                  ],
                ] else
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: patient.allergies
                        .map(
                          (allergy) => Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 13,
                              vertical: 7,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFDAD6),
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: const Color(0x33BA1A1A),
                                width: 1,
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 14,
                                  color: Color(0xFF93000A),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  allergy,
                                  style: const TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 14,
                                    fontWeight: FontWeight.w400,
                                    color: Color(0xFF93000A),
                                    letterSpacing: 0.1,
                                    height: 20 / 14,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        )
                        .toList(),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Clinical Decision Support Widget (Figma Node 10:4484 - 10:4491)
  // Background #F3F4F5, 20px radius, 1px border #E1E3E4, padding 21px
  // ---------------------------------------------------------------------------
  Widget _buildClinicalDecisionSupportWidget() {
    String vitalsSummary = 'No recent vitals recorded for this patient.';
    if (_latestVitals.isNotEmpty) {
      final sys = _latestVitals['systolicBp'] ?? _latestVitals['systolic'];
      final dia = _latestVitals['diastolicBp'] ?? _latestVitals['diastolic'];
      final hr = _latestVitals['heartRate'];
      final temp = _latestVitals['temperature'];
      final parts = <String>[];
      if (sys != null && dia != null) parts.add('BP: $sys/$dia mmHg');
      if (hr != null) parts.add('HR: $hr bpm');
      if (temp != null) parts.add('Temp: $temp');
      if (parts.isNotEmpty) {
        vitalsSummary = 'Latest recorded vitals: ${parts.join(' • ')}';
      }
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xFFF3F4F5),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Row(
            children: [
              Icon(
                Icons.lightbulb_outline_rounded,
                size: 18,
                color: Color(0xFF006971),
              ),
              SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Clinical Insights',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: Color(0xFF006971),
                    height: 22 / 15,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            vitalsSummary,
            style: const TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 13,
              fontWeight: FontWeight.w400,
              color: Color(0xFF494552),
              height: 19 / 13,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildClinicalAssessmentSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Clinical Assessment & Diagnosis',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
              height: 24 / 16,
            ),
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_chief_complaint'),
            label: 'Chief Complaint *',
            controller: _chiefComplaintController,
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_symptoms'),
            label: 'Symptoms *',
            controller: _symptomsController,
            isTextarea: true,
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_diagnosis_field'),
            label: 'Primary Diagnosis *',
            controller: _diagnosisController,
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_additional_diagnosis'),
            label: 'Additional Diagnosis (Optional)',
            controller: _additionalDiagnosisController,
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_clinical_findings'),
            label: 'Clinical Findings / Examination Notes (Optional)',
            controller: _clinicalFindingsController,
            isTextarea: true,
          ),
        ],
      ),
    );
  }

  Widget _buildAdviceAndFollowUpSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Medical Advice & Follow-up',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
              height: 24 / 16,
            ),
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_medical_advice'),
            label: 'General Medical Advice',
            controller: _medicalAdviceController,
            isTextarea: true,
          ),
          const SizedBox(height: 12),
          _buildFloatingInputField(
            key: const Key('prescription_builder_follow_up'),
            label: 'Follow-up Instructions (Optional)',
            controller: _followUpController,
            isTextarea: true,
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Search & Add Section (Figma Node 10:4493 - 10:4553)
  // ---------------------------------------------------------------------------
  Widget _buildSearchAndAddSection() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x0D000000),
            offset: Offset(0, 2),
            blurRadius: 4,
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Heading (Node 10:4494)
          const Text(
            'Add Medication',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
              height: 24 / 16,
            ),
          ),
          const SizedBox(height: 12),

          // Search Input (single clean outer border; disable theme inner borders)
          ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 48),
            child: Container(
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
              child: Row(
                children: [
                  const Icon(
                    Icons.search_rounded,
                    size: 20,
                    color: Color(0xFF494552),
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
                        hintText: 'Search drug database...',
                        hintStyle: TextStyle(
                          fontFamily: 'Plus Jakarta Sans',
                          fontSize: 14,
                          color: Color(0xB3494552),
                        ),
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        errorBorder: InputBorder.none,
                        focusedErrorBorder: InputBorder.none,
                        isDense: true,
                        contentPadding: EdgeInsets.symmetric(vertical: 10),
                      ),
                    onSubmitted: (query) async {
                      if (query.trim().isNotEmpty) {
                        try {
                          final results = await CptService().searchCpt(query.trim());
                          if (results.isNotEmpty && mounted) {
                            final first = results.first;
                            final name = first['name']?.toString() ?? query;
                            setState(() {
                              _medicineNameController.text = name;
                            });
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                content: Text('Found catalog item: $name'),
                                duration: const Duration(seconds: 1),
                                backgroundColor: const Color(0xFF28006D),
                              ),
                            );
                            return;
                          }
                        } catch (_) {}
                        setState(() {
                          _medicineNameController.text = query;
                        });
                      }
                    },
                  ),
                ),
                InkWell(
                  key: const Key('prescription_builder_dictate_button'),
                  onTap: () {
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Listening for voice dictation...'),
                        duration: Duration(seconds: 1),
                        backgroundColor: Color(0xFF5B14B8),
                      ),
                    );
                  },
                  borderRadius: BorderRadius.circular(9999),
                  child: const Padding(
                    padding: EdgeInsets.all(8.0),
                    child: Icon(
                      Icons.mic_none_rounded,
                      size: 20,
                      color: Color(0xFF494552),
                    ),
                  ),
                ),
              ],
            ),
            ),
          ),
          const SizedBox(height: 16),

          // Form Grid (Node 10:4506 - 10:4548)
          // 1. Medicine Name
          _buildFloatingInputField(
            key: const Key('prescription_builder_medicine_name'),
            label: 'Medicine Name',
            controller: _medicineNameController,
          ),
          const SizedBox(height: 16),

          // 2. Dosage
          _buildFloatingInputField(
            key: const Key('prescription_builder_dosage'),
            label: 'Dosage',
            controller: _dosageController,
          ),
          const SizedBox(height: 16),

          // 3. Frequency (Dropdown)
          _buildDropdownField(
            label: 'Frequency',
            controller: _frequencyController,
            options: _frequencyOptions,
          ),
          const SizedBox(height: 16),

          // 4. Duration
          _buildFloatingInputField(
            key: const Key('prescription_builder_duration'),
            label: 'Duration',
            controller: _durationController,
          ),
          const SizedBox(height: 16),

          // 5. Route (Dropdown)
          _buildDropdownField(
            label: 'Route',
            controller: _routeController,
            options: _routeOptions,
          ),
          const SizedBox(height: 16),

          // 6. Patient Instructions (Textarea)
          _buildFloatingInputField(
            key: const Key('prescription_builder_instructions'),
            label: 'Patient Instructions',
            controller: _instructionsController,
            isTextarea: true,
          ),
          const SizedBox(height: 16),

          // Button: Add to Order (Node 10:4550)
          Align(
            alignment: Alignment.centerRight,
            child: InkWell(
              key: const Key('prescription_builder_add_to_order_button'),
              onTap: _addMedicationToOrder,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFE1E3E4),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.add_rounded, size: 14, color: Color(0xFF191C1D)),
                    SizedBox(width: 8),
                    Text(
                      'Add to Order',
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 14,
                        fontWeight: FontWeight.w400,
                        color: Color(0xFF191C1D),
                        letterSpacing: 0.1,
                        height: 20 / 14,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // Single-border input widget: label above one clean bordered surface
  Widget _buildFloatingInputField({
    Key? key,
    required String label,
    required TextEditingController controller,
    bool isTextarea = false,
  }) {
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Color(0xFFCBC4D4), width: 1),
    );
    final focusedBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(10),
      borderSide: const BorderSide(color: Color(0xFF5B14B8), width: 1.5),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF494552),
            letterSpacing: 0.2,
            height: 16 / 12,
          ),
        ),
        const SizedBox(height: 6),
        TextField(
          key: key,
          controller: controller,
          minLines: isTextarea ? 2 : 1,
          maxLines: isTextarea ? 5 : 1,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 14,
            fontWeight: FontWeight.w400,
            color: Color(0xFF191C1D),
            height: 20 / 14,
          ),
          decoration: InputDecoration(
            filled: true,
            fillColor: const Color(0xFFF8F9FA),
            isDense: true,
            contentPadding: EdgeInsets.symmetric(
              horizontal: 14,
              vertical: isTextarea ? 12 : 12,
            ),
            border: border,
            enabledBorder: border,
            focusedBorder: focusedBorder,
            disabledBorder: border,
            errorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFBA1A1A), width: 1),
            ),
            focusedErrorBorder: OutlineInputBorder(
              borderRadius: BorderRadius.circular(10),
              borderSide: const BorderSide(color: Color(0xFFBA1A1A), width: 1.5),
            ),
          ),
        ),
      ],
    );
  }

  // Dropdown selector matching the exact single-border input style
  Widget _buildDropdownField({
    required String label,
    required TextEditingController controller,
    required List<String> options,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: Color(0xFF494552),
            letterSpacing: 0.2,
            height: 16 / 12,
          ),
        ),
        const SizedBox(height: 6),
        PopupMenuButton<String>(
          initialValue: controller.text,
          onSelected: (String val) {
            setState(() {
              controller.text = val;
            });
          },
          itemBuilder: (BuildContext context) {
            return options.map((String opt) {
              return PopupMenuItem<String>(
                value: opt,
                child: Text(
                  opt,
                  style: const TextStyle(
                    fontFamily: 'Plus Jakarta Sans',
                    fontSize: 14,
                    color: Color(0xFF191C1D),
                  ),
                ),
              );
            }).toList();
          },
          child: Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 46),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: const Color(0xFFCBC4D4), width: 1),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    controller.text,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 14,
                      fontWeight: FontWeight.w400,
                      color: Color(0xFF191C1D),
                      height: 20 / 14,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                const Icon(
                  Icons.keyboard_arrow_down_rounded,
                  size: 20,
                  color: Color(0xFF494552),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Current Prescription List (Figma Node 10:4554 - 10:4578)
  // Section heading + White cards with pill icon, medicine info, edit & delete buttons
  // ---------------------------------------------------------------------------
  Widget _buildCurrentPrescriptionList() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Padding(
          padding: EdgeInsets.symmetric(horizontal: 4),
          child: Text(
            'Current Prescription',
            style: TextStyle(
              fontFamily: 'Plus Jakarta Sans',
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Color(0xFF191C1D),
              height: 24 / 16,
            ),
          ),
        ),
        const SizedBox(height: 12),

        if (_prescriptionItems.isEmpty)
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 18),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
            ),
            child: const Center(
              child: Text(
                'No medications added yet.',
                style: TextStyle(
                  fontFamily: 'Plus Jakarta Sans',
                  fontSize: 14,
                  color: Color(0xFF494552),
                ),
              ),
            ),
          )
        else
          ..._prescriptionItems.asMap().entries.map((entry) {
            final index = entry.key;
            final item = entry.value;

            return Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(20),
                border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x0D000000),
                    offset: Offset(0, 2),
                    blurRadius: 4,
                  ),
                ],
              ),
              child: Column(
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Circular Pill Icon Container (Node 10:4561)
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: const Color(
                            0xFF3F1D8B,
                          ).withValues(alpha: 0.20),
                        ),
                        child: const Icon(
                          Icons.medication_outlined,
                          size: 20,
                          color: Color(0xFF3F1D8B),
                        ),
                      ),
                      const SizedBox(width: 12),

                      // Details (Node 10:4564)
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              item.medicineName,
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF191C1D),
                                height: 24 / 16,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${item.dosage} • ${item.route} • ${item.frequency} • ${item.duration}',
                              style: const TextStyle(
                                fontFamily: 'Plus Jakarta Sans',
                                fontSize: 14,
                                fontWeight: FontWeight.w400,
                                color: Color(0xFF494552),
                                height: 20 / 14,
                              ),
                            ),
                            const SizedBox(height: 2),
                            RichText(
                              text: TextSpan(
                                text: 'Sig: ',
                                style: const TextStyle(
                                  fontFamily: 'Plus Jakarta Sans',
                                  fontSize: 12,
                                  fontWeight: FontWeight.w400,
                                  color: Color(0xFF191C1D),
                                  letterSpacing: 0.5,
                                  height: 16 / 12,
                                ),
                                children: [
                                  TextSpan(
                                    text: item.instructions,
                                    style: const TextStyle(
                                      color: Color(0xFF494552),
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

                  // Actions: Edit & Remove (Node 10:4571 - 10:4578)
                  Row(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      // Edit Button (Node 10:4573)
                      InkWell(
                        key: Key('prescription_builder_edit_$index'),
                        onTap: () => _editMedication(index),
                        borderRadius: BorderRadius.circular(9999),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          child: const Icon(
                            Icons.edit_outlined,
                            size: 18,
                            color: Color(0xFF494552),
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),

                      // Remove Button (Node 10:4576)
                      InkWell(
                        key: Key('prescription_builder_remove_$index'),
                        onTap: () => _removeMedication(index),
                        borderRadius: BorderRadius.circular(9999),
                        child: Container(
                          padding: const EdgeInsets.all(8),
                          child: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                            color: Color(0xFFBA1A1A),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            );
          }),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Interaction Alert Indicator (Figma Node 10:4579 - 10:4585)
  // Background #F3F4F5, 20px radius, 1px border #E1E3E4, padding 17px
  // ---------------------------------------------------------------------------
  Widget _buildInteractionAlertIndicator() {
    final resp = _interactionResponse;
    final hasConflict = resp != null && resp.hasConflict;
    final statusText = _prescriptionItems.isEmpty
        ? 'Add medications to check clinical interactions'
        : (resp == null
            ? 'Ready to run drug interaction & allergy check'
            : (hasConflict
                ? '${resp.totalAlertsCount} interaction/allergy alert(s) detected (${resp.severity})'
                : 'No interaction alerts detected'));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
      decoration: BoxDecoration(
        color: hasConflict ? const Color(0xFFFEF3C7) : const Color(0xFFF3F4F5),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: hasConflict ? const Color(0xFFF59E0B) : const Color(0xFFE1E3E4),
          width: 1,
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(
            hasConflict
                ? Icons.warning_amber_rounded
                : Icons.verified_user_outlined,
            size: 20,
            color: hasConflict ? const Color(0xFF92400E) : const Color(0xFF006971),
          ),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              statusText,
              style: TextStyle(
                fontFamily: 'Plus Jakarta Sans',
                fontSize: 14,
                fontWeight: FontWeight.w400,
                color: hasConflict ? const Color(0xFF92400E) : const Color(0xFF494552),
                letterSpacing: 0.1,
                height: 20 / 14,
              ),
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildBottomActionsBar(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA).withValues(alpha: 0.96),
        border: const Border(
          top: BorderSide(color: Color(0xFFE1E3E4), width: 1),
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          child: SizedBox(
            width: double.infinity,
            height: 52,
            child: Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(9999),
              child: InkWell(
                key: const Key('prescription_builder_review_prescription_button'),
                onTap: _isCheckingInteractions ? null : _handleReviewInteractions,
                borderRadius: BorderRadius.circular(9999),
                child: Ink(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(9999),
                    gradient: const LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    ),
                    boxShadow: const [
                      BoxShadow(
                        color: Color(0x335B14B8),
                        offset: Offset(0, 4),
                        blurRadius: 8,
                      ),
                    ],
                  ),
                  child: Center(
                    child: _isCheckingInteractions
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  'Review Prescription',
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Plus Jakarta Sans',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w600,
                                    color: Colors.white,
                                    letterSpacing: 0.1,
                                  ),
                                ),
                              ),
                              SizedBox(width: 8),
                              Icon(
                                Icons.arrow_forward_rounded,
                                size: 18,
                                color: Colors.white,
                              ),
                            ],
                          ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
