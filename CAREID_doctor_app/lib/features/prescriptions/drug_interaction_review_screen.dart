import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/routes/app_routes.dart';
import '../../data/models/api_models.dart';
import '../../data/models/clinical_models.dart' hide PrescriptionItem;
import '../../data/services/careid_api_services.dart';
import 'prescription_builder_screen.dart';

String screeningMissingDataMessage(String code) {
  switch (code) {
    case 'ALLERGY_HISTORY_NOT_DOCUMENTED':
      return 'Allergy history is not documented for this clinical subject.';
    case 'MEDICATION_HISTORY_NOT_DOCUMENTED':
      return 'Current medication history is not documented for this clinical subject.';
    case 'MEDICATION_OWNERSHIP_OR_CONTENT_UNVERIFIED':
      return 'Medication history contains records with unverified clinical ownership or content. Authorized clinical reconciliation is required.';
    case 'ALLERGY_DATA_UNAVAILABLE':
      return 'Allergy data is unavailable. Retry after clinical data access is restored.';
    case 'MEDICATION_DATA_UNAVAILABLE':
      return 'Medication data is unavailable. Retry after clinical data access is restored.';
    default:
      return 'Required screening evidence could not be verified.';
  }
}

/// Drug Interaction Review screen — Real clinical safety check & prescription submission (F14).
class DrugInteractionReviewScreen extends StatefulWidget {
  final DrugInteractionCheckResponse? interactionResult;
  final dynamic routeArgsOverride;

  const DrugInteractionReviewScreen({
    super.key,
    this.interactionResult,
    this.routeArgsOverride,
  });

  @override
  State<DrugInteractionReviewScreen> createState() =>
      _DrugInteractionReviewScreenState();
}

class _DrugInteractionReviewScreenState
    extends State<DrugInteractionReviewScreen> {
  bool _initialized = false;
  bool _isChecking = false;
  bool _isSubmitting = false;
  String? _checkError;
  String? _submitError;

  List<PrescriptionItem> _items = const [];
  DrugInteractionCheckResponse? _result;
  String? _appointmentId;
  String? _encounterId;
  String? _doctorId;
  String _bookingAccountId = '';
  String _clinicalSubjectType = 'SELF';
  String _clinicalSubjectId = '';
  String? _familyMemberId;
  Patient? _patient;
  String _chiefComplaint = '';
  String _symptoms = '';
  String _diagnosis = '';
  String _additionalDiagnosis = '';
  String _clinicalFindings = '';
  String _medicalAdvice = '';
  String _followUpInstructions = '';
  String _notes = '';
  String _consultationDate = DateTime.now().toIso8601String().split('T').first;
  String? _facilityName;
  String _idempotencyKey = '';
  String? _allergyStatus;
  List<String> _assessedAllergies = const [];
  String? _medicationHistoryStatus;
  List<String> _assessedCurrentMedications = const [];
  final TextEditingController _inlineAllergyController = TextEditingController();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      _parseArgs();
    }
  }

  void _parseArgs() {
    final rawArgs =
        widget.routeArgsOverride ?? ModalRoute.of(context)?.settings.arguments;

    if (widget.interactionResult != null) {
      _result = widget.interactionResult;
    }

    if (rawArgs is List<PrescriptionItem>) {
      _items = rawArgs;
    } else if (rawArgs is Map) {
      final rawItems = rawArgs['items'];
      if (rawItems is List<PrescriptionItem>) {
        _items = rawItems;
      } else if (rawItems is List) {
        _items = rawItems.whereType<PrescriptionItem>().toList();
      }
      if (rawArgs['interactionResult'] is DrugInteractionCheckResponse) {
        _result = rawArgs['interactionResult'] as DrugInteractionCheckResponse;
      }
      _appointmentId = rawArgs['appointmentId']?.toString();
      _encounterId = rawArgs['encounterId']?.toString();
      _doctorId = rawArgs['doctorId']?.toString();
      _patient = rawArgs['patient'] is Patient ? rawArgs['patient'] as Patient : null;
      _familyMemberId = rawArgs['familyMemberId']?.toString() ?? _patient?.familyMemberId;
      final rawType = rawArgs['clinicalSubjectType']?.toString() ??
          rawArgs['recipientType']?.toString() ??
          _patient?.clinicalSubjectType;
      _clinicalSubjectType = rawType?.toUpperCase() ?? ((_familyMemberId != null && _familyMemberId!.isNotEmpty) ? 'FAMILY_MEMBER' : 'SELF');
      _bookingAccountId = (rawArgs['bookingAccountId'] ??
              rawArgs['patientProfileId'] ??
              _patient?.resolvedBookingAccountId ??
              '')
          .toString();
      _clinicalSubjectId = (rawArgs['clinicalSubjectId'] ??
              (_clinicalSubjectType == 'FAMILY_MEMBER'
                  ? _familyMemberId
                  : _bookingAccountId) ??
              _patient?.resolvedSubjectId ??
              '')
          .toString();
      _chiefComplaint = (rawArgs['chiefComplaint'] ?? '').toString();
      _symptoms = (rawArgs['symptoms'] ?? '').toString();
      _diagnosis = (rawArgs['diagnosis'] ?? '').toString();
      _additionalDiagnosis = (rawArgs['additionalDiagnosis'] ?? '').toString();
      _clinicalFindings = (rawArgs['clinicalFindings'] ?? '').toString();
      _medicalAdvice = (rawArgs['medicalAdvice'] ?? '').toString();
      _followUpInstructions = (rawArgs['followUpInstructions'] ?? '').toString();
      _notes = (rawArgs['notes'] ?? '').toString();
      final rawDate = rawArgs['consultationDate']?.toString();
      if (rawDate != null && rawDate.isNotEmpty) {
        _consultationDate = rawDate.split('T').first;
      }
      _facilityName = rawArgs['facilityName']?.toString();
      _idempotencyKey = rawArgs['idempotencyKey']?.toString() ?? '';
      _allergyStatus = rawArgs['allergyStatus']?.toString();
      if (rawArgs['assessedAllergies'] is List) {
        _assessedAllergies = (rawArgs['assessedAllergies'] as List).map((e) => e.toString()).toList();
      }
      _medicationHistoryStatus = rawArgs['medicationHistoryStatus']?.toString();
      if (rawArgs['assessedCurrentMedications'] is List) {
        _assessedCurrentMedications = (rawArgs['assessedCurrentMedications'] as List).map((e) => e.toString()).toList();
      }
    }

    if (_idempotencyKey.isEmpty) {
      final rand = math.Random.secure().nextInt(1 << 30).toRadixString(16);
      _idempotencyKey = 'rx_${DateTime.now().microsecondsSinceEpoch}_$rand';
    }

    if (_result != null && !_result!.matchesSubject(_bookingAccountId, _clinicalSubjectType, _familyMemberId)) {
      _result = null;
    }
    if (_result == null && _items.isNotEmpty) {
      _runInteractionCheck();
    }
  }

  Future<void> _runInteractionCheck() async {
    if (_items.isEmpty) return;
    if (!_hasExactSubject) {
      setState(() { _result = null; _checkError = 'Clinical subject could not be verified.'; });
      return;
    }
    setState(() {
      _isChecking = true;
      _checkError = null;
      _result = null;
    });
    try {
      final res = await InteractionService().checkInteractions(
        patientProfileId:
            _bookingAccountId.isNotEmpty ? _bookingAccountId : null,
        familyMemberId:
            (_familyMemberId != null && _familyMemberId!.isNotEmpty)
                ? _familyMemberId
                : null,
        recipientType: _clinicalSubjectType,
        clinicalSubjectId: _clinicalSubjectId.isNotEmpty ? _clinicalSubjectId : (_familyMemberId ?? _bookingAccountId),
        appointmentId: _appointmentId,
        encounterId: _encounterId,
        allergyStatus: _allergyStatus,
        assessedAllergies: _assessedAllergies,
        medicationHistoryStatus: _medicationHistoryStatus,
        assessedCurrentMedications: _assessedCurrentMedications,
        medications: _items.map((e) => e.toApiItem()).toList(),
      );
      if (!mounted) return;
      setState(() {
        _result = res;
        _isChecking = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isChecking = false;
        _checkError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  bool get _hasExactSubject => _bookingAccountId.isNotEmpty &&
      (_clinicalSubjectType == 'SELF' && _familyMemberId == null && _clinicalSubjectId == _bookingAccountId ||
       _clinicalSubjectType == 'FAMILY_MEMBER' && _familyMemberId != null && _familyMemberId!.isNotEmpty && _familyMemberId != _bookingAccountId && _clinicalSubjectId == _familyMemberId);

  bool get _screeningReady => _hasExactSubject && !_isChecking && _checkError == null &&
      _result != null &&
      (_result!.issuable ?? (_result!.isComplete && _result!.severity != 'MAJOR')) &&
      _result!.matchesSubject(_bookingAccountId, _clinicalSubjectType, _familyMemberId);

  Future<void> _submitPrescription() async {
    if (_isSubmitting) return;
    if (!_screeningReady) {
      setState(() => _submitError = 'Safety screening is incomplete for the selected clinical subject. Review clinical records and retry.');
      return;
    }
    if (_bookingAccountId.isEmpty) {
      setState(() {
        _submitError = 'Cannot submit prescription without a verified patient account.';
      });
      return;
    }
    if (_items.isEmpty) {
      setState(() {
        _submitError = 'No medications to prescribe.';
      });
      return;
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final payload = <String, dynamic>{
        if (_appointmentId != null && _appointmentId!.isNotEmpty)
          'appointmentId': _appointmentId,
        if (_encounterId != null && _encounterId!.isNotEmpty)
          'encounterId': _encounterId,
        'recipientType': _clinicalSubjectType,
        if (_familyMemberId != null && _familyMemberId!.isNotEmpty)
          'familyMemberId': _familyMemberId,
        'clinicalSubjectType': _clinicalSubjectType,
        if (_clinicalSubjectId.isNotEmpty)
          'clinicalSubjectId': _clinicalSubjectId,
        'bookingAccountId': _bookingAccountId,
        'idempotencyKey': _idempotencyKey,
        'title': _diagnosis.isNotEmpty
            ? 'Rx: $_diagnosis'
            : 'Clinical Prescription',
        if (_chiefComplaint.isNotEmpty) 'chiefComplaint': _chiefComplaint,
        if (_symptoms.isNotEmpty) 'symptoms': _symptoms,
        if (_diagnosis.isNotEmpty) 'diagnosis': _diagnosis,
        if (_additionalDiagnosis.isNotEmpty) 'additionalDiagnosis': _additionalDiagnosis,
        if (_clinicalFindings.isNotEmpty) 'clinicalFindings': _clinicalFindings,
        if (_medicalAdvice.isNotEmpty) 'medicalAdvice': _medicalAdvice,
        if (_followUpInstructions.isNotEmpty) 'followUpInstructions': _followUpInstructions,
        if (_notes.isNotEmpty) 'notes': _notes,
        if (_allergyStatus != null && _allergyStatus!.isNotEmpty) 'allergyStatus': _allergyStatus,
        if (_assessedAllergies.isNotEmpty) 'assessedAllergies': _assessedAllergies,
        if (_medicationHistoryStatus != null && _medicationHistoryStatus!.isNotEmpty) 'medicationHistoryStatus': _medicationHistoryStatus,
        if (_assessedCurrentMedications.isNotEmpty) 'assessedCurrentMedications': _assessedCurrentMedications,
        if (_facilityName != null && _facilityName!.isNotEmpty)
          'facilityName': _facilityName,
        'status': 'ACTIVE',
        'items': _items.map((e) => e.toApiItem()).toList(),
      };

      final created = await DoctorService().addPatientPrescription(
        _bookingAccountId,
        payload,
      );
      final createdId = created['id']?.toString() ?? '';
      if (createdId.isEmpty) {
        throw Exception('Server did not return a created prescription ID.');
      }

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            (_appointmentId != null && _appointmentId!.isNotEmpty)
                ? 'Prescription issued & consultation completed.'
                : 'Prescription issued successfully.',
          ),
          backgroundColor: const Color(0xFF006971),
        ),
      );
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.prescriptionPreview,
        arguments: {
          'prescriptionId': createdId,
          'patientProfileId': _bookingAccountId,
          'familyMemberId': _familyMemberId,
          'recipientType': _clinicalSubjectType,
          if (_doctorId != null && _doctorId!.isNotEmpty) 'doctorId': _doctorId,
          'prescriptionData': created,
        },
      );
    } catch (e) {
      if (!mounted) return;
      final msg = e.toString().replaceFirst('Exception: ', '');
      setState(() {
        _isSubmitting = false;
        _submitError = msg;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Submission failed: $msg'),
          backgroundColor: const Color(0xFFBA1A1A),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final result = _result;
    final hasConflict = result?.hasConflict ?? false;

    final doctorName = (ModalRoute.of(context)?.settings.arguments is Map
            ? (ModalRoute.of(context)!.settings.arguments as Map)['doctorName']?.toString()
            : null) ??
        'Attending Physician';

    return Scaffold(
      resizeToAvoidBottomInset: true,
      bottomNavigationBar: _buildBottomActionsArea(context, hasConflict: hasConflict),
      body: Container(
        width: double.infinity,
        height: double.infinity,
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment(-0.8, -0.6),
            end: Alignment(0.8, 0.6),
            stops: [0.0, 0.5, 1.0],
            colors: [Color(0xFFFFF7ED), Color(0xFFF5F3FF), Color(0xFFF5F3FF)],
          ),
        ),
        child: SafeArea(
          bottom: false,
          child: Column(
            children: [
              _buildTopAppBar(context),
              Expanded(
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 28),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 800),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _buildPrescriptionSummaryCard(doctorName),
                          const SizedBox(height: 16),
                          _buildMedicationsReviewCard(),
                          const SizedBox(height: 16),
                          if (_submitError != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(14),
                              margin: const EdgeInsets.only(bottom: 16),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFDAD6),
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(
                                  color: const Color(0xFFBA1A1A),
                                ),
                              ),
                              child: Text(
                                _submitError!,
                                style: const TextStyle(
                                  color: Color(0xFF93000A),
                                  fontWeight: FontWeight.w500,
                                ),
                              ),
                            ),
                          ],
                          if (_isChecking)
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Column(
                                children: [
                                  CircularProgressIndicator(),
                                  SizedBox(height: 12),
                                  Text('Validating clinical safety & allergies...'),
                                ],
                              ),
                            )
                          else if (_checkError != null) ...[
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.all(16),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: BorderRadius.circular(16),
                                border: Border.all(
                                  color: const Color(0xFFBA1A1A),
                                ),
                              ),
                              child: Column(
                                children: [
                                  Text(
                                    'Safety validation error: $_checkError',
                                    textAlign: TextAlign.center,
                                  ),
                                  const SizedBox(height: 12),
                                  ElevatedButton(
                                    onPressed: _runInteractionCheck,
                                    child: const Text('Retry Validation'),
                                  ),
                                ],
                              ),
                            ),
                          ] else if (result == null && _items.isEmpty) ...[
                            const Padding(
                              padding: EdgeInsets.symmetric(vertical: 32),
                              child: Text(
                                'No prescription items provided for review.',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ] else if (result != null) ...[
                            _buildClinicalHistoryStatusCard(result),
                            const SizedBox(height: 16),
                            if (result.isComplete && !hasConflict) _buildNoConflictCard(),
                            if (hasConflict) ...[
                              _buildAlertHeaderSection(result),
                              const SizedBox(height: 16),
                              ...result.interactions.map(
                                (i) => Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _buildInteractionDetailsCard(i),
                                ),
                              ),
                              ...result.duplicateTherapyAlerts.map(
                                (d) => Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _buildDuplicateWarningCard(d),
                                ),
                              ),
                              ...result.allergyAlerts.map(
                                (a) => Padding(
                                  padding: const EdgeInsets.only(bottom: 16),
                                  child: _buildAllergyConflictCard(a),
                                ),
                              ),
                            ],
                          ],
                        ],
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

  Widget _buildPrescriptionSummaryCard(String doctorName) {
    final patientName = _patient?.name.isNotEmpty == true ? _patient!.name : 'Patient';
    final careId = (_patient?.careId.isNotEmpty == true)
        ? _patient!.careId
        : (_clinicalSubjectId.isNotEmpty ? _clinicalSubjectId : _bookingAccountId);
    final apptRef = (_appointmentId != null && _appointmentId!.isNotEmpty)
        ? 'APT-${_appointmentId!.substring(0, math.min(8, _appointmentId!.length)).toUpperCase()}'
        : 'Direct Prescription';
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE1E3E4)),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), offset: Offset(0, 2), blurRadius: 4),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prescription Review',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 12),
          _summaryRow('Patient', '$patientName ($careId)'),
          if (_chiefComplaint.isNotEmpty)
            _summaryRow('Chief Complaint', _chiefComplaint),
          if (_symptoms.isNotEmpty)
            _summaryRow('Symptoms', _symptoms),
          _summaryRow('Primary Diagnosis', _diagnosis.isNotEmpty ? _diagnosis : 'Not specified'),
          if (_additionalDiagnosis.isNotEmpty)
            _summaryRow('Additional Diagnosis', _additionalDiagnosis),
          if (_clinicalFindings.isNotEmpty)
            _summaryRow('Clinical Findings', _clinicalFindings),
          _summaryRow(
            'Known Allergies',
            (_patient?.allergies.isNotEmpty == true)
                ? _patient!.allergies.join(', ')
                : 'No known allergies recorded',
          ),
          if (_medicalAdvice.isNotEmpty)
            _summaryRow('Medical Advice', _medicalAdvice),
          if (_followUpInstructions.isNotEmpty)
            _summaryRow('Follow-up', _followUpInstructions),
          _summaryRow('Prescribing Doctor', doctorName),
          _summaryRow('Consultation Date', _consultationDate),
          _summaryRow(
            'Consultation Ref',
            _facilityName?.isNotEmpty == true ? '$apptRef • $_facilityName' : apptRef,
          ),
        ],
      ),
    );
  }

  Widget _summaryRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 132,
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 13,
                fontWeight: FontWeight.w500,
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
                color: const Color(0xFF191C1D),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMedicationsReviewCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFE1E3E4)),
        boxShadow: const [
          BoxShadow(color: Color(0x0D000000), offset: Offset(0, 2), blurRadius: 4),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prescribed Medications (${_items.length})',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 12),
          ..._items.map(
            (item) => Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: const Color(0xFFF8F9FA),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: const Color(0xFFE1E3E4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${item.medicineName} • ${item.dosage}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 15,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF28006D),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    '${item.frequency} • ${item.duration}${item.route.isNotEmpty ? ' • ${item.route}' : ''}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 13,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  if (item.instructions.isNotEmpty) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Instructions: ${item.instructions}',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 13,
                        color: const Color(0xFF191C1D),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _historyStateLabel(String? state, {required String kind}) {
    switch (state) {
      case 'ASSESSED_PRESENT':
        return kind == 'allergy'
            ? 'Documented allergies on file'
            : 'Active medications on file';
      case 'ASSESSED_NEGATIVE':
        return kind == 'allergy'
            ? 'Confirmed: No Known Allergies (NKDA)'
            : 'Confirmed: No current medications';
      case 'UNKNOWN':
        return 'Unknown (proceeding with clinical caution)';
      case 'NO_HISTORICAL_RECORDS':
        return 'First-time patient — no prior records on file';
      case 'UNAVAILABLE':
        return 'Temporarily unavailable';
      default:
        return kind == 'allergy'
            ? ((_patient?.allergies.isNotEmpty == true)
                ? 'Documented allergies on file'
                : 'No prior allergy records')
            : 'No prior medication records';
    }
  }

  Widget _buildClinicalHistoryStatusCard(DrugInteractionCheckResponse result) {
    final needsAllergyAssessment = result.missingData.contains('ALLERGY_HISTORY_NOT_DOCUMENTED') ||
        result.allergyHistoryState == 'NO_HISTORICAL_RECORDS';
    final isUnknown = result.allergyHistoryState == 'UNKNOWN' ||
        result.medicationHistoryState == 'UNKNOWN';

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: needsAllergyAssessment
            ? const Color(0xFFFFF8E1)
            : (isUnknown ? const Color(0xFFF3F4F5) : const Color(0xFFF0FDF4)),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: needsAllergyAssessment
              ? const Color(0xFFF59E0B)
              : (isUnknown ? const Color(0xFFCBC4D4) : const Color(0xFF86EFAC)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Clinical History Status',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 15,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Allergy History: ${_historyStateLabel(result.allergyHistoryState, kind: 'allergy')}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'Current Medications: ${_historyStateLabel(result.medicationHistoryState, kind: 'medication')}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13,
              color: const Color(0xFF494552),
            ),
          ),
          if (needsAllergyAssessment) ...[
            const SizedBox(height: 12),
            Text(
              'Confirm allergy status for this visit to enable issuance:',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: const Color(0xFF92400E),
              ),
            ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                ChoiceChip(
                  key: const Key('review_confirm_nkda_chip'),
                  label: const Text('No Known Allergies (NKDA)'),
                  selected: _allergyStatus == 'ASSESSED_NONE',
                  onSelected: (_) {
                    setState(() {
                      _allergyStatus = 'ASSESSED_NONE';
                      _assessedAllergies = const [];
                    });
                    _runInteractionCheck();
                  },
                ),
                ChoiceChip(
                  key: const Key('review_confirm_unknown_allergy_chip'),
                  label: const Text('History Unknown'),
                  selected: _allergyStatus == 'UNKNOWN',
                  onSelected: (_) {
                    setState(() {
                      _allergyStatus = 'UNKNOWN';
                      _assessedAllergies = const [];
                    });
                    _runInteractionCheck();
                  },
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  @override
  void dispose() {
    _inlineAllergyController.dispose();
    super.dispose();
  }

  Widget _buildNoConflictCard() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: const BoxDecoration(
              color: Color(0xFFD1FAE5),
              shape: BoxShape.circle,
            ),
            child: const Icon(
              Icons.verified_user_rounded,
              size: 44,
              color: Color(0xFF065F46),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'No Drug Interactions or Allergy Conflicts Detected',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF191C1D),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'No conflicts were detected for ${_items.length} medication(s) using the documented CareID history. Review the patient’s current medications and allergies before confirming.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              color: const Color(0xFF494552),
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // TOP APP BAR (Node 10:4669)
  // ==========================================
  Widget _buildTopAppBar(BuildContext context) {
    return Container(
      height: 64,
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
      padding: const EdgeInsets.symmetric(horizontal: 24),
      child: SafeArea(
        bottom: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.center,
          children: [
            // Button - Go back (Node 10:4671)
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(9999),
              child: InkWell(
                borderRadius: BorderRadius.circular(9999),
                onTap: () => Navigator.pop(context),
                child: const SizedBox(
                  width: 32,
                  height: 32,
                  child: Center(
                    child: Icon(
                      Icons.arrow_back,
                      size: 20,
                      color: Color(0xFF494552),
                    ),
                  ),
                ),
              ),
            ),

            // Heading 1 (Node 10:4674)
            Expanded(
              child: Center(
                child: Text(
                  'Prescription Review',
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 20,
                    fontWeight: FontWeight.w600,
                    color: const Color(0xFF28006D),
                    letterSpacing: 0,
                  ),
                ),
              ),
            ),

            // Button - Notifications (Node 10:4676)
            Material(
              color: Colors.transparent,
              borderRadius: BorderRadius.circular(9999),
              child: InkWell(
                borderRadius: BorderRadius.circular(9999),
                onTap: () {
                  Navigator.pushNamed(context, AppRoutes.notificationCenter);
                },
                child: const SizedBox(
                  width: 32,
                  height: 36,
                  child: Center(
                    child: Icon(
                      Icons.notifications_none_rounded,
                      size: 20,
                      color: Color(0xFF494552),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ==========================================
  // ALERT HEADER SECTION (Node 10:4606)
  // ==========================================
  Widget _buildAlertHeaderSection(DrugInteractionCheckResponse result) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              color: const Color(0xFFFEF3C7),
              shape: BoxShape.circle,
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.05),
                  offset: const Offset(0, 1),
                  blurRadius: 1,
                ),
              ],
            ),
            child: Center(
              child: CustomPaint(
                size: const Size(44, 38),
                painter: _AlertTrianglePainter(),
              ),
            ),
          ),
          const SizedBox(height: 16),

          Text(
            'Potential Interaction\nDetected',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 24,
              fontWeight: FontWeight.w600,
              color: const Color(0xFF191C1D),
              height: 32 / 24,
            ),
          ),
          const SizedBox(height: 8),

          Text(
            '${result.totalAlertsCount} safety alert(s) (${result.severity}). Please review the conflicts below before proceeding.',
            textAlign: TextAlign.center,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 14,
              fontWeight: FontWeight.w400,
              color: const Color(0xFF494552),
              height: 20 / 14,
            ),
          ),
        ],
      ),
    );
  }

  // ==========================================
  // CARD 1: INTERACTION DETAILS CARD
  // ==========================================
  Widget _buildInteractionDetailsCard(DrugInteractionResultModel item) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xD9FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x4DFFFFFF), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      padding: const EdgeInsets.fromLTRB(24, 21, 21, 21),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              Expanded(
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CustomPaint(
                      size: const Size(14, 18),
                      painter: _PillBottlePainter(),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Drug-Drug Interaction',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF191C1D),
                          height: 24 / 16,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 2,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFFFEF3C7),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  item.severity,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF92400E),
                    letterSpacing: 0.5,
                    height: 16 / 12,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),

          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: const Color(0xFFE1E3E4), width: 1),
            ),
            padding: const EdgeInsets.all(13),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'PRESCRIBING',
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF494552),
                          letterSpacing: 0.6,
                          height: 16 / 12,
                        ),
                      ),
                      Text(
                        item.medicationA,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF191C1D),
                          height: 24 / 16,
                        ),
                      ),
                    ],
                  ),
                ),

                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: CustomPaint(
                    size: const Size(34, 16),
                    painter: _InteractionArrowsPainter(),
                  ),
                ),

                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Text(
                        'INTERACTS WITH',
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: const Color(0xFF494552),
                          letterSpacing: 0.6,
                          height: 16 / 12,
                        ),
                      ),
                      Text(
                        item.medicationB,
                        textAlign: TextAlign.right,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 16,
                          fontWeight: FontWeight.w600,
                          color: const Color(0xFF191C1D),
                          height: 24 / 16,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              color: const Color(0xFFF8F9FA),
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: CustomPaint(
                    size: const Size(20, 20),
                    painter: _InfoCirclePainter(),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (item.description.isNotEmpty) ...[
                        Text(
                          item.description,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                            color: const Color(0xFF191C1D),
                            height: 20 / 14,
                          ),
                        ),
                        const SizedBox(height: 4),
                      ],
                      Text(
                        item.clinicalRecommendation.isNotEmpty
                            ? item.clinicalRecommendation
                            : 'Review clinical necessity and monitor patient.',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w400,
                          color: const Color(0xFF494552),
                          height: 20 / 14,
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

  // ==========================================
  // CARD 2: DUPLICATE WARNING CARD
  // ==========================================
  Widget _buildDuplicateWarningCard(DuplicateTherapyAlertModel alert) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xD9FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x4DFFFFFF), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: const Color(0xFF0EA5E9)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 21, 21, 21),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Container(
                      width: 33,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFE0F2FE),
                        borderRadius: BorderRadius.circular(16.5),
                      ),
                      child: Center(
                        child: CustomPaint(
                          size: const Size(17, 20),
                          painter: _DuplicateDocumentPainter(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Duplicate Medication${alert.therapeuticClass.isNotEmpty ? ' (${alert.therapeuticClass})' : ''}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: const Color(0xFF191C1D),
                            height: 24 / 16,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          alert.warning.isNotEmpty
                              ? alert.warning
                              : '${alert.drugA} and ${alert.drugB} represent duplicate therapy.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            color: const Color(0xFF494552),
                            height: 20 / 14,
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
      ),
    );
  }

  // ==========================================
  // CARD 3: ALLERGY CONFLICT CARD
  // ==========================================
  Widget _buildAllergyConflictCard(AllergyAlertModel alert) {
    return Container(
      width: double.infinity,
      decoration: BoxDecoration(
        color: const Color(0xD9FFFFFF),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0x4DFFFFFF), width: 1),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, 2),
            blurRadius: 8,
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(20),
        child: Stack(
          children: [
            Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              child: Container(width: 4, color: const Color(0xFFBA1A1A)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 21, 21, 21),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Container(
                      width: 36,
                      height: 42,
                      decoration: BoxDecoration(
                        color: const Color(0xFFFFDAD6),
                        borderRadius: BorderRadius.circular(18),
                      ),
                      child: Center(
                        child: CustomPaint(
                          size: const Size(20, 20),
                          painter: _AllergyHazardPainter(),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 16),

                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            Expanded(
                              child: Text(
                                'Allergy Alert: ${alert.drugName}',
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: const Color(0xFF191C1D),
                                  height: 24 / 16,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: const Color(0xFFFFDAD6),
                                borderRadius: BorderRadius.circular(9999),
                              ),
                              child: Text(
                                alert.severity,
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w500,
                                  color: const Color(0xFF93000A),
                                  letterSpacing: 0.5,
                                  height: 16 / 12,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          alert.reaction.isNotEmpty
                              ? 'Matched allergy: ${alert.allergyMatched}. ${alert.reaction}'
                              : 'Patient has a documented allergy to ${alert.allergyMatched}.',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14,
                            color: const Color(0xFF494552),
                            height: 20 / 14,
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
      ),
    );
  }

  // ==========================================
  // BOTTOM ACTIONS AREA
  // ==========================================
  Widget _buildBottomActionsArea(
    BuildContext context, {
    required bool hasConflict,
  }) {
    final primaryLabel = (_appointmentId != null && _appointmentId!.isNotEmpty)
        ? 'Issue Prescription & Complete Consultation'
        : 'Issue Prescription';

    return Container(
      decoration: BoxDecoration(
        color: const Color(0xFFF8F9FA).withValues(alpha: 0.96),
        border: const Border(
          top: BorderSide(color: Color(0xFFCBC4D4), width: 1),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.05),
            offset: const Offset(0, -4),
            blurRadius: 16,
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 12),
          child: Row(
            children: [
              OutlinedButton(
                key: const Key('interaction_review_edit_button'),
                onPressed: _isSubmitting ? null : () => Navigator.pop(context),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(76, 52),
                  side: const BorderSide(color: Color(0xFF7A7583)),
                  shape: const StadiumBorder(),
                ),
                child: Text(
                  'Edit',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 14,
                    fontWeight: FontWeight.w500,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: SizedBox(
                  height: 52,
                  child: Material(
                    color: Colors.transparent,
                    borderRadius: BorderRadius.circular(9999),
                    child: InkWell(
                      key: const Key('interaction_review_submit_button'),
                      borderRadius: BorderRadius.circular(9999),
                      onTap: _isSubmitting || !_screeningReady ? null : _submitPrescription,
                      child: Ink(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            colors: _screeningReady
                                ? const [Color(0xFFA44CFF), Color(0xFF5B14B8)]
                                : const [Color(0xFFBDBDBD), Color(0xFF9E9E9E)],
                          ),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Center(
                          child: _isSubmitting
                              ? const SizedBox(
                                  width: 20,
                                  height: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.white,
                                  ),
                                )
                              : Padding(
                                  padding: const EdgeInsets.symmetric(horizontal: 14),
                                  child: Text(
                                    primaryLabel,
                                    textAlign: TextAlign.center,
                                    maxLines: 2,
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
}

// =========================================================================
// CUSTOM PAINTERS MATCHING EXACT FIGMA VECTORS
// =========================================================================

/// Exact amber warning triangle from Node 10:4610 (44x38)
class _AlertTrianglePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF59E0B)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 44.0, size.height / 38.0);

    // M0 38L22 0L44 38H0V38
    final triangle = Path()
      ..moveTo(0, 38)
      ..lineTo(22, 0)
      ..lineTo(44, 38)
      ..close();

    // Inner cutout to make it hollow
    final innerCutout = Path()
      ..moveTo(6, 34)
      ..lineTo(22, 6)
      ..lineTo(38, 34)
      ..close();

    final hollowPath = Path.combine(
      PathOperation.difference,
      triangle,
      innerCutout,
    );
    canvas.drawPath(hollowPath, paint);

    // Exclamation point stem: M20 26H24V16H20V26
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(20, 16, 4, 10),
        const Radius.circular(1),
      ),
      paint,
    );

    // Exclamation point dot: circle at (22, 30) radius 2
    canvas.drawCircle(const Offset(22, 30), 2, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact pill bottle with cross icon from Node 10:4620 (14x18)
class _PillBottlePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFF59E0B)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 14.0, size.height / 18.0);

    // Cap: M1 2V0H13V2H1
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(1, 0, 12, 2),
        const Radius.circular(0.5),
      ),
      paint,
    );

    // Bottle outline: M2 18 ...
    final bottle = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(0, 3, 14, 15),
          const Radius.circular(2),
        ),
      );

    // Cross: M5.5 14.5H8.5V12H11V9H8.5V6.5H5.5V9H3V12H5.5V14.5
    final cross = Path()
      ..moveTo(5.5, 14.5)
      ..lineTo(8.5, 14.5)
      ..lineTo(8.5, 12)
      ..lineTo(11, 12)
      ..lineTo(11, 9)
      ..lineTo(8.5, 9)
      ..lineTo(8.5, 6.5)
      ..lineTo(5.5, 6.5)
      ..lineTo(5.5, 9)
      ..lineTo(3, 9)
      ..lineTo(3, 12)
      ..lineTo(5.5, 12)
      ..close();

    final innerBottle = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          const Rect.fromLTWH(1.5, 4.5, 11, 12),
          const Radius.circular(1),
        ),
      );

    final hollowBottle = Path.combine(
      PathOperation.difference,
      bottle,
      innerBottle,
    );

    canvas.drawPath(hollowBottle, paint);
    canvas.drawPath(cross, paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact interaction exchange arrows with exclamation mark from Node 10:4632 (34x16)
class _InteractionArrowsPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = const Color(0xFF494552)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final fillPaint = Paint()
      ..color = const Color(0xFF494552)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 34.0, size.height / 16.0);

    // Left curved arrow (top left to bottom right)
    final topArrow = Path()
      ..moveTo(12, 14)
      ..arcToPoint(
        const Offset(12, 2),
        radius: const Radius.circular(6),
        clockwise: false,
      );
    canvas.drawPath(topArrow, strokePaint);

    // Arrowhead for top left: pointing down at (8, 14)
    final topHead = Path()
      ..moveTo(8, 11)
      ..lineTo(12, 15)
      ..lineTo(14, 11)
      ..close();
    canvas.drawPath(topHead, fillPaint);

    // Right curved arrow (bottom right to top left)
    final bottomArrow = Path()
      ..moveTo(22, 2)
      ..arcToPoint(
        const Offset(22, 14),
        radius: const Radius.circular(6),
        clockwise: false,
      );
    canvas.drawPath(bottomArrow, strokePaint);

    // Arrowhead for bottom right: pointing up at (26, 2)
    final bottomHead = Path()
      ..moveTo(20, 5)
      ..lineTo(22, 1)
      ..lineTo(26, 5)
      ..close();
    canvas.drawPath(bottomHead, fillPaint);

    // Center exclamation mark:
    // Stem: (17, 3) to (17, 9)
    canvas.drawLine(const Offset(17, 3), const Offset(17, 9), strokePaint);
    // Dot at (17, 12)
    canvas.drawCircle(const Offset(17, 12), 1.2, fillPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact blue recommendation info icon from Node 10:4640 (20x22)
class _InfoCirclePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF0EA5E9)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 20.0, size.height / 22.0);

    // Outer circle ring
    final outer = Path()..addOval(const Rect.fromLTWH(0, 2, 20, 20));
    final inner = Path()..addOval(const Rect.fromLTWH(2, 4, 16, 16));
    final ring = Path.combine(PathOperation.difference, outer, inner);
    canvas.drawPath(ring, paint);

    // Center 'i' dot: (10, 8) radius 1.2
    canvas.drawCircle(const Offset(10, 8), 1.2, paint);

    // Center 'i' stem: (9, 11) to (11, 17)
    canvas.drawRect(const Rect.fromLTWH(9, 11, 2, 6), paint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact duplicate document icon from Node 10:4649 (17x20)
class _DuplicateDocumentPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final strokePaint = Paint()
      ..color = const Color(0xFF0369A1)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    canvas.save();
    canvas.scale(size.width / 17.0, size.height / 20.0);

    // Back document corner/lines:
    final backDoc = Path()
      ..moveTo(2, 14)
      ..lineTo(2, 2)
      ..lineTo(11, 2);
    canvas.drawPath(backDoc, strokePaint);

    // Front document rectangle with rounded corner:
    final frontDoc = RRect.fromRectAndRadius(
      const Rect.fromLTWH(5, 5, 11, 14),
      const Radius.circular(2),
    );
    canvas.drawRRect(frontDoc, strokePaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact allergy hazard biohazard/snowflake icon from Node 10:4659 (20x20)
class _AllergyHazardPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF93000A)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.0
      ..strokeCap = StrokeCap.round;

    final dotPaint = Paint()
      ..color = const Color(0xFF93000A)
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 20.0, size.height / 20.0);

    // 8-pointed star / cross
    final center = const Offset(10, 10);
    // Vertical line
    canvas.drawLine(const Offset(10, 2), const Offset(10, 18), paint);
    // Horizontal line
    canvas.drawLine(const Offset(2, 10), const Offset(18, 10), paint);
    // Diagonal 1
    canvas.drawLine(
      const Offset(4.34, 4.34),
      const Offset(15.66, 15.66),
      paint,
    );
    // Diagonal 2
    canvas.drawLine(
      const Offset(15.66, 4.34),
      const Offset(4.34, 15.66),
      paint,
    );

    // Center circular dot
    canvas.drawCircle(center, 1.8, dotPaint);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Exact edit pencil icon from Node 10:4685 (13.5x13.5)
class _EditPencilPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.white
      ..style = PaintingStyle.fill;

    canvas.save();
    canvas.scale(size.width / 13.5, size.height / 13.5);

    final path = Path()
      ..moveTo(1.5, 12)
      ..lineTo(2.57, 12)
      ..lineTo(9.9, 4.67)
      ..lineTo(8.83, 3.6)
      ..lineTo(1.5, 10.93)
      ..close()
      ..moveTo(0, 13.5)
      ..lineTo(0, 10.31)
      ..lineTo(9.9, 0.43)
      ..cubicTo(10.2, 0.15, 10.58, 0, 10.97, 0)
      ..cubicTo(11.36, 0, 11.74, 0.15, 12.04, 0.45)
      ..lineTo(13.07, 1.5)
      ..cubicTo(13.37, 1.8, 13.5, 2.18, 13.5, 2.55)
      ..cubicTo(13.5, 2.94, 13.33, 3.3, 13.07, 3.62)
      ..lineTo(3.19, 13.5)
      ..close();

    canvas.drawPath(path, paint);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
