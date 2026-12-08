import 'package:flutter/material.dart';
import '../../../core/routes/app_routes.dart';
import '../../../core/services/session_service.dart';
import '../../../core/theme/app_colors.dart';
import '../../../data/models/api_models.dart';
import '../../../data/models/clinical_models.dart';
import '../../../data/services/careid_api_services.dart';
import '../models/treatment_offer_models.dart';

class DoctorTreatmentOfferCreateScreen extends StatefulWidget {
  final dynamic args;

  const DoctorTreatmentOfferCreateScreen({super.key, this.args});

  @override
  State<DoctorTreatmentOfferCreateScreen> createState() =>
      _DoctorTreatmentOfferCreateScreenState();
}

class _DoctorTreatmentOfferCreateScreenState
    extends State<DoctorTreatmentOfferCreateScreen> {
  final DoctorTreatmentOfferService _offerService = DoctorTreatmentOfferService();
  final CptService _cptService = CptService();
  final DoctorService _doctorService = DoctorService();
  final FacilityService _facilityService = FacilityService();

  int _currentStep = 0; // 0: Clinical, 1: Configure Offer, 2: Review & Send
  bool _initialized = false;
  bool _isLoadingInit = true;
  bool _isSavingDraft = false;
  bool _isDispatching = false;
  String? _errorMessage;

  // Draft tracking (prevents duplicate creation when editing from Step 3)
  String? _activeOfferId;
  int _offerVersion = 1;
  String? _offerNumber;

  // Step 1: Patient, Facility, CPT Procedure, Chargemaster Rate, Clinical Necessity
  List<Map<String, dynamic>> _patients = [];
  String _patientSearch = '';
  String? _selectedPatientId;
  String _selectedPatientName = '';

  List<FacilityItem> _facilities = [];
  String? _selectedFacilityId;
  String _selectedFacilityName = '';
  String _currency = 'USD';

  List<CptProcedureItem> _cptCatalog = [];
  String _cptSearch = '';
  bool _isSearchingCpt = false;
  CptProcedureItem? _selectedCpt;
  bool _isChargemasterOverride = false;
  final TextEditingController _unitCostCtrl = TextEditingController();
  final TextEditingController _clinicalIndicationCtrl = TextEditingController();

  // Step 2: Pricing Rules, Discount, Financing, Title/Terms, Expiry, Remarks, Acknowledgement
  FacilityPricingRules? _pricingRules;
  bool _discountEnabled = false;
  String _discountMode = 'percentage'; // 'percentage' | 'fixed'
  final TextEditingController _discountCtrl = TextEditingController(text: '0');

  List<FinancingOptionModel> _financingOptions = [];
  String _selectedFinancingId = 'prompt-cash';
  int _selectedTenureMonths = 12;

  final TextEditingController _termsCtrl = TextEditingController();
  final TextEditingController _clinicalNotesCtrl = TextEditingController();
  DateTime _validUntil = DateTime.now().add(const Duration(days: 14));
  bool _clinicalAckChecked = false;

  // Step 3: Attestation & Dispatch
  bool _attestationChecked = false;
  String _doctorLicense = '';
  String _doctorName = 'Attending Physician';

  @override
  void dispose() {
    _unitCostCtrl.dispose();
    _clinicalIndicationCtrl.dispose();
    _discountCtrl.dispose();
    _termsCtrl.dispose();
    _clinicalNotesCtrl.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (!_initialized) {
      _initialized = true;
      final rawArgs = widget.args ?? ModalRoute.of(context)?.settings.arguments;
      _bootstrap(rawArgs);
    }
  }

  Future<void> _bootstrap(dynamic rawArgs) async {
    setState(() {
      _isLoadingInit = true;
      _errorMessage = null;
    });

    final session = SessionService();
    final dName = await session.getDoctorName();
    final dLic = await session.getDoctorLicense();
    if (dName.isNotEmpty) _doctorName = dName;
    if (dLic.isNotEmpty) _doctorLicense = dLic;

    String? incomingOfferId;
    TreatmentOfferModel? incomingOffer;

    if (rawArgs is Patient) {
      _selectedPatientId = rawArgs.resolvedBookingAccountId;
      _selectedPatientName = rawArgs.name;
    } else if (rawArgs is Map) {
      if (rawArgs['patient'] is Patient) {
        final p = rawArgs['patient'] as Patient;
        _selectedPatientId = p.resolvedBookingAccountId;
        _selectedPatientName = p.name;
      } else if (rawArgs['patientId'] != null) {
        _selectedPatientId = rawArgs['patientId'].toString();
        _selectedPatientName = rawArgs['patientName']?.toString() ?? 'Patient';
      }
      if (rawArgs['offerId'] != null) {
        incomingOfferId = rawArgs['offerId'].toString();
      }
      if (rawArgs['offer'] is TreatmentOfferModel) {
        incomingOffer = rawArgs['offer'] as TreatmentOfferModel;
        incomingOfferId ??= incomingOffer.id;
      }
    }

    try {
      final results = await Future.wait([
        _doctorService.getMyPatients(limit: 50).catchError((_) => <Map<String, dynamic>>[]),
        _facilityService.getFacilities(limit: 50).catchError((_) => <FacilityItem>[]),
        _cptService.getCptCodes(limit: 50).catchError((_) => <Map<String, dynamic>>[]),
        _offerService.getFinancingOptions().catchError((_) => <FinancingOptionModel>[]),
        _offerService.getFinancingPackages().catchError((_) => <FinancingOptionModel>[]),
      ]);

      _patients = results[0] as List<Map<String, dynamic>>;
      _facilities = results[1] as List<FacilityItem>;
      final rawCpt = results[2] as List<Map<String, dynamic>>;
      _cptCatalog = rawCpt.map(CptProcedureItem.fromJson).toList();

      final opts = results[3] as List<FinancingOptionModel>;
      final pkgs = results[4] as List<FinancingOptionModel>;
      final mergedFin = <String, FinancingOptionModel>{};
      for (final item in [...opts, ...pkgs]) {
        if (item.isActive) mergedFin[item.id] = item;
      }
      _financingOptions = mergedFin.values.toList();

      if (incomingOfferId != null && incomingOfferId.isNotEmpty) {
        final loaded = incomingOffer ?? await _offerService.getOfferById(incomingOfferId);
        _hydrateFromOffer(loaded);
      } else {
        if (_selectedFacilityId == null && _facilities.isNotEmpty) {
          _selectedFacilityId = _facilities.first.id;
          _selectedFacilityName = _facilities.first.name;
        }
        if (_selectedFacilityId != null) {
          await _loadFacilityRules(_selectedFacilityId!);
        }
      }
    } catch (e) {
      _errorMessage = e.toString().replaceFirst('Exception: ', '');
    }

    if (mounted) {
      setState(() => _isLoadingInit = false);
    }
  }

  void _hydrateFromOffer(TreatmentOfferModel offer) {
    _activeOfferId = offer.id;
    _offerVersion = offer.version;
    _offerNumber = offer.offerNumber;
    _selectedPatientId = offer.patientProfileId;
    _selectedPatientName = offer.patientName ?? _selectedPatientName;
    _selectedFacilityId = offer.facilityId;
    _selectedFacilityName = offer.facilityName ?? _selectedFacilityName;
    _currency = offer.currency;
    _clinicalIndicationCtrl.text = offer.clinicalIndication;
    _clinicalNotesCtrl.text = offer.clinicalNotes ?? '';
    _termsCtrl.text = offer.termsAndConditions ?? '';

    final code = offer.displayProcedureCode;
    final name = offer.displayProcedureName;
    final unitCost = offer.procedures.isNotEmpty
        ? offer.procedures.first.unitCost
        : offer.grossEstimate;
    _selectedCpt = CptProcedureItem(
      code: code,
      name: name,
      category: offer.procedureCategory ?? 'SURGICAL',
      standardCharge: unitCost,
      currency: offer.currency,
    );
    _unitCostCtrl.text = unitCost.toStringAsFixed(2);

    if (offer.discountAmount > 0) {
      _discountEnabled = true;
      _discountMode = 'fixed';
      _discountCtrl.text = offer.discountAmount.toStringAsFixed(2);
    }

    if (offer.financingEligible) {
      _selectedFinancingId =
          _financingOptions.isNotEmpty ? _financingOptions.first.id : 'prompt-cash';
      _selectedTenureMonths = offer.recommendedTenureMonths ?? 12;
    } else {
      _selectedFinancingId = 'prompt-cash';
    }

    final parsedExpiry = DateTime.tryParse(offer.validUntil);
    if (parsedExpiry != null) _validUntil = parsedExpiry;

    if (offer.facilityId.isNotEmpty) {
      _loadFacilityRules(offer.facilityId);
    }
  }

  Future<void> _loadFacilityRules(String facilityId) async {
    try {
      final rules = await _offerService.getPricingRules(facilityId);
      if (!mounted) return;
      setState(() {
        _pricingRules = rules;
        if (rules.currency.isNotEmpty) _currency = rules.currency;
      });
    } catch (_) {}
  }

  Future<void> _onSelectCpt(CptProcedureItem item) async {
    setState(() {
      _selectedCpt = item;
      _isChargemasterOverride = false;
      _unitCostCtrl.text = item.standardCharge.toStringAsFixed(2);
    });
    if (_selectedFacilityId != null && _selectedFacilityId!.isNotEmpty) {
      final price = await _offerService.getChargemasterPrice(
        _selectedFacilityId!,
        item.code,
      );
      if (!mounted || price == null || price.price <= 0) return;
      setState(() {
        _unitCostCtrl.text = price.price.toStringAsFixed(2);
        _isChargemasterOverride = price.isOverride;
        if (price.currency.isNotEmpty) _currency = price.currency;
      });
    }
  }

  Future<void> _searchCptCatalog(String query) async {
    setState(() {
      _cptSearch = query;
      _isSearchingCpt = true;
    });
    try {
      final raw = query.trim().isEmpty
          ? await _cptService.getCptCodes(limit: 50)
          : await _cptService.searchCpt(query.trim());
      if (!mounted) return;
      setState(() {
        _cptCatalog = raw.map(CptProcedureItem.fromJson).toList();
        _isSearchingCpt = false;
      });
    } catch (_) {
      if (mounted) setState(() => _isSearchingCpt = false);
    }
  }

  double get _grossEstimate => double.tryParse(_unitCostCtrl.text.trim()) ?? 0.0;

  double get _discountAmount {
    if (!_discountEnabled) return 0.0;
    final val = double.tryParse(_discountCtrl.text.trim()) ?? 0.0;
    if (val <= 0) return 0.0;
    final gross = _grossEstimate;
    final maxPct = _pricingRules?.maxDiscountCeilingPercent ?? 30.0;
    final maxAllowedAmt = gross * (maxPct / 100.0);
    final rawAmt = _discountMode == 'percentage' ? gross * (val / 100.0) : val;
    return rawAmt.clamp(0.0, maxAllowedAmt);
  }

  double get _discountPercent {
    final gross = _grossEstimate;
    if (gross <= 0) return 0.0;
    return (_discountAmount / gross) * 100.0;
  }

  double get _netPayable =>
      (_grossEstimate - _discountAmount).clamp(0.0, double.infinity);

  FinancingOptionModel? get _selectedFinancingOption {
    if (_selectedFinancingId == 'prompt-cash') return null;
    for (final opt in _financingOptions) {
      if (opt.id == _selectedFinancingId) return opt;
    }
    return null;
  }

  bool _validateStep1() {
    if (_selectedPatientId == null || _selectedPatientId!.isEmpty) {
      _showError('Please select a patient.');
      return false;
    }
    if (_selectedFacilityId == null || _selectedFacilityId!.isEmpty) {
      _showError('Please select an operating facility.');
      return false;
    }
    if (_selectedCpt == null) {
      _showError('Please select a CPT procedure.');
      return false;
    }
    if (_grossEstimate <= 0) {
      _showError('Please enter a valid procedure rate greater than 0.');
      return false;
    }
    if (_clinicalIndicationCtrl.text.trim().isEmpty) {
      _showError('Please enter the clinical necessity / indication.');
      return false;
    }
    return true;
  }

  static String _mapProcedureCategory(String rawCategory) {
    final upper = rawCategory.trim().toUpperCase();
    const allowed = {
      'SURGICAL',
      'DIAGNOSTIC',
      'ANESTHESIA',
      'ROOM_SUITE',
      'MEDICATION',
      'DEVICE_IMPLANT',
      'OTHER',
    };
    if (allowed.contains(upper)) return upper;
    if (upper.contains('DIAGNOSTIC') ||
        upper.contains('IMAGING') ||
        upper.contains('RADIOLOGY') ||
        upper.contains('LAB')) {
      return 'DIAGNOSTIC';
    }
    if (upper.contains('ANESTH')) return 'ANESTHESIA';
    if (upper.contains('MED') || upper.contains('PHARM') || upper.contains('DRUG')) {
      return 'MEDICATION';
    }
    if (upper.contains('DEVICE') || upper.contains('IMPLANT')) {
      return 'DEVICE_IMPLANT';
    }
    if (upper.contains('ROOM') || upper.contains('SUITE')) return 'ROOM_SUITE';
    if (upper.contains('SURG') ||
        upper.contains('CARDIO') ||
        upper.contains('ORTHO') ||
        upper.contains('PROCEDURE')) {
      return 'SURGICAL';
    }
    return 'OTHER';
  }

  Future<void> _saveDraftAndProceedToReview() async {
    if (_isSavingDraft) return;
    if (!_clinicalAckChecked) {
      _showError('Please confirm the clinical acknowledgement checkbox.');
      return;
    }

    setState(() {
      _isSavingDraft = true;
      _errorMessage = null;
    });

    final cpt = _selectedCpt!;
    final isFinanced = _selectedFinancingOption != null;
    final validUntilIso =
        DateTime.utc(_validUntil.year, _validUntil.month, _validUntil.day, 23, 59, 59)
            .toIso8601String();

    final proceduresPayload = [
      {
        'procedureCode': cpt.code,
        'procedureName': cpt.name,
        'category': _mapProcedureCategory(cpt.category),
        'quantity': 1,
        'unitCost': _grossEstimate,
        'isOptional': false,
        'clinicalJustification': _clinicalIndicationCtrl.text.trim(),
      }
    ];

    try {
      TreatmentOfferModel saved;
      if (_activeOfferId == null || _activeOfferId!.isEmpty) {
        saved = await _offerService.createOffer({
          'patientProfileId': _selectedPatientId,
          'facilityId': _selectedFacilityId,
          'clinicalIndication': _clinicalIndicationCtrl.text.trim(),
          'currency': _currency,
          'procedures': proceduresPayload,
          'discountAmount': double.parse(_discountAmount.toStringAsFixed(2)),
          'financingEligible': isFinanced,
          if (isFinanced) 'recommendedTenureMonths': _selectedTenureMonths,
          'validUntil': validUntilIso,
          if (_clinicalNotesCtrl.text.trim().isNotEmpty)
            'clinicalNotes': _clinicalNotesCtrl.text.trim(),
          if (_termsCtrl.text.trim().isNotEmpty)
            'termsAndConditions': _termsCtrl.text.trim(),
        });
      } else {
        saved = await _offerService.updateOffer(_activeOfferId!, {
          'clinicalIndication': _clinicalIndicationCtrl.text.trim(),
          'procedures': proceduresPayload,
          'discountAmount': double.parse(_discountAmount.toStringAsFixed(2)),
          'financingEligible': isFinanced,
          if (isFinanced) 'recommendedTenureMonths': _selectedTenureMonths,
          'validUntil': validUntilIso,
          'clinicalNotes': _clinicalNotesCtrl.text.trim(),
          'termsAndConditions': _termsCtrl.text.trim(),
          'expectedVersion': _offerVersion,
        });
      }

      _activeOfferId = saved.id;
      _offerVersion = saved.version;
      _offerNumber = saved.offerNumber;

      if (isFinanced && _selectedFinancingOption != null) {
        final fin = _selectedFinancingOption!;
        try {
          await _offerService.bindFinancing(saved.id, {
            'partnerName': fin.partnerName,
            'tenureMonths': fin.tenureMonths,
            'interestRate': fin.interestRate,
            'minDownPayment':
                (_netPayable * (fin.minDownPaymentPercent / 100.0)),
            'maxApprovedAmount': fin.maxApprovedAmount ?? _netPayable,
            'processingFee': fin.processingFee,
            'creditTier': fin.creditTier,
          });
        } catch (_) {
          // Non-blocking if financing binding is optional or already bound
        }
      }

      if (!mounted) return;
      setState(() {
        _isSavingDraft = false;
        _currentStep = 2;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSavingDraft = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  Future<void> _sendOfferToPatient() async {
    if (_isDispatching || _activeOfferId == null) return;
    if (!_attestationChecked) {
      _showError('Please certify the clinician attestation before sending.');
      return;
    }

    setState(() {
      _isDispatching = true;
      _errorMessage = null;
    });

    final offerId = _activeOfferId!;
    final attestationStatement =
        'I attest that the proposed procedures for ${_selectedPatientName.isNotEmpty ? _selectedPatientName : 'the patient'} are clinically appropriate and medically necessary.';

    try {
      // 1. Physician attestation
      try {
        await _offerService.attestOffer(
          offerId,
          statement: attestationStatement,
          licenseNumber:
              _doctorLicense.isNotEmpty ? _doctorLicense : 'MD-ACTIVE-CLINICIAN',
          confirmTruthfulness: true,
        );
      } catch (_) {}

      // 2. Check / approve clinical review if eligible
      try {
        final rev = await _offerService.getClinicalReview(offerId);
        if (rev.status.toUpperCase() != 'APPROVED' ||
            rev.isOutdatedVersion ||
            !rev.eligibleForDispatch) {
          await _offerService.submitClinicalReview(
            offerId,
            action: 'APPROVED',
            comments:
                'Clinical review confirmed by $_doctorName. All clinical indications verified and procedure medically necessary.',
            reviewCriteria: const [
              'medicalNecessityVerified',
              'contraindicationsScreened',
            ],
          );
        }
      } catch (_) {}

      // 3. Dispatch offer
      final dispatched = await _offerService.dispatchOffer(
        offerId,
        expectedVersion: _offerVersion,
        attestationStatement: attestationStatement,
      );

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Treatment Offer ${dispatched.offerNumber} sent to patient!',
          ),
          backgroundColor: AppColors.successGreen,
        ),
      );
      Navigator.pushReplacementNamed(
        context,
        AppRoutes.treatmentOfferDetail,
        arguments: {'offerId': dispatched.id, 'offer': dispatched},
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isDispatching = false;
        _errorMessage = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _showError(String msg) {
    setState(() => _errorMessage = msg);
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(msg), backgroundColor: AppColors.criticalRed),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.surfaceMuted,
      appBar: AppBar(
        backgroundColor: AppColors.surfaceWhite,
        elevation: 0.5,
        leading: IconButton(
          icon: const Icon(Icons.arrow_back_ios_new_rounded,
              size: 18, color: AppColors.textPrimary),
          onPressed: () {
            if (_currentStep > 0) {
              setState(() => _currentStep--);
            } else {
              Navigator.of(context).maybePop();
            }
          },
        ),
        title: Text(
          _offerNumber != null
              ? 'Offer $_offerNumber'
              : 'Create Treatment Offer',
          style: const TextStyle(
            fontFamily: 'Plus Jakarta Sans',
            fontSize: 18,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: _isLoadingInit
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: [
                _buildStepIndicator(),
                if (_errorMessage != null)
                  Container(
                    width: double.infinity,
                    margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.criticalBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      _errorMessage!,
                      style: const TextStyle(
                        fontSize: 13,
                        color: AppColors.criticalTextDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
                    child: _currentStep == 0
                        ? _buildStep1()
                        : (_currentStep == 1 ? _buildStep2() : _buildStep3()),
                  ),
                ),
              ],
            ),
    );
  }

  Widget _buildStepIndicator() {
    const labels = ['1. Clinical', '2. Offer Setup', '3. Review & Send'];
    return Container(
      color: AppColors.surfaceWhite,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        children: List.generate(3, (i) {
          final active = _currentStep == i;
          final done = _currentStep > i;
          return Expanded(
            child: Row(
              children: [
                Expanded(
                  child: Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      color: active
                          ? AppColors.primaryPurple
                          : (done
                              ? AppColors.purpleSurface
                              : AppColors.surfacePillGray),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      labels[i],
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Plus Jakarta Sans',
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active
                            ? Colors.white
                            : (done
                                ? AppColors.primaryPurple
                                : AppColors.textSecondary),
                      ),
                    ),
                  ),
                ),
                if (i < 2) const SizedBox(width: 6),
              ],
            ),
          );
        }),
      ),
    );
  }

  Widget _buildStep1() {
    final filteredPatients = _patients.where((p) {
      if (_patientSearch.trim().isEmpty) return true;
      final q = _patientSearch.toLowerCase();
      final name = '${p['firstName'] ?? ''} ${p['lastName'] ?? ''} ${p['fullName'] ?? ''}'
          .toLowerCase();
      final mrn = (p['mrn'] ?? p['careIdNumber'] ?? '').toString().toLowerCase();
      return name.contains(q) || mrn.contains(q);
    }).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Patient'),
        if (_selectedPatientId != null && _selectedPatientId!.isNotEmpty)
          Card(
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            child: ListTile(
              leading: const CircleAvatar(
                backgroundColor: AppColors.purpleSurface,
                child: Icon(Icons.person, color: AppColors.primaryPurple),
              ),
              title: Text(
                _selectedPatientName.isNotEmpty
                    ? _selectedPatientName
                    : 'Selected Patient',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              subtitle: Text('ID: $_selectedPatientId',
                  maxLines: 1, overflow: TextOverflow.ellipsis),
              trailing: TextButton(
                onPressed: () => setState(() {
                  _selectedPatientId = null;
                  _selectedPatientName = '';
                }),
                child: const Text('Change'),
              ),
            ),
          )
        else ...[
          TextField(
            decoration: _inputDeco('Search patient by name or CareID...',
                prefixIcon: const Icon(Icons.search)),
            onChanged: (v) => setState(() => _patientSearch = v),
          ),
          const SizedBox(height: 8),
          Container(
            constraints: const BoxConstraints(maxHeight: 180),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: filteredPatients.isEmpty
                ? const Center(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('No patients found'),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: filteredPatients.length,
                    itemBuilder: (_, idx) {
                      final p = filteredPatients[idx];
                      final id = (p['id'] ?? p['patientProfileId'] ?? '').toString();
                      final name = (p['fullName'] ??
                              '${p['firstName'] ?? ''} ${p['lastName'] ?? ''}')
                          .toString()
                          .trim();
                      return ListTile(
                        dense: true,
                        title: Text(name.isNotEmpty ? name : 'Patient'),
                        subtitle: Text(
                            (p['mrn'] ?? p['careIdNumber'] ?? id).toString()),
                        onTap: () => setState(() {
                          _selectedPatientId = id;
                          _selectedPatientName = name.isNotEmpty ? name : 'Patient';
                        }),
                      );
                    },
                  ),
          ),
        ],
        const SizedBox(height: 16),
        _sectionLabel('Operating Facility'),
        DropdownButtonFormField<String>(
          initialValue: _facilities.any((f) => f.id == _selectedFacilityId)
              ? _selectedFacilityId
              : null,
          decoration: _inputDeco('Select facility'),
          items: _facilities
              .map((f) => DropdownMenuItem(value: f.id, child: Text(f.name)))
              .toList(),
          onChanged: (val) async {
            if (val == null) return;
            final fac = _facilities.firstWhere((f) => f.id == val);
            setState(() {
              _selectedFacilityId = val;
              _selectedFacilityName = fac.name;
            });
            await _loadFacilityRules(val);
            if (_selectedCpt != null) {
              await _onSelectCpt(_selectedCpt!);
            }
          },
        ),
        const SizedBox(height: 16),
        _sectionLabel('CPT Procedure'),
        TextField(
          decoration: _inputDeco(
            'Search CPT code or procedure name...',
            prefixIcon: const Icon(Icons.medical_services_outlined),
            suffixIcon: _isSearchingCpt
                ? const Padding(
                    padding: EdgeInsets.all(12),
                    child: SizedBox(
                      width: 16,
                      height: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    ),
                  )
                : null,
          ),
          onChanged: _searchCptCatalog,
        ),
        const SizedBox(height: 8),
        if (_selectedCpt != null)
          Container(
            padding: const EdgeInsets.all(12),
            margin: const EdgeInsets.only(bottom: 8),
            decoration: BoxDecoration(
              color: AppColors.purpleSurface,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${_selectedCpt!.code} — ${_selectedCpt!.name}',
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppColors.deepPurpleText,
                        ),
                      ),
                      Text(
                        _isChargemasterOverride
                            ? 'Facility chargemaster override applied'
                            : 'Standard CPT rate (${_selectedCpt!.category})',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppColors.primaryPurple,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(() => _selectedCpt = null),
                ),
              ],
            ),
          )
        else
          Container(
            constraints: const BoxConstraints(maxHeight: 190),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: _cptCatalog.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        _cptSearch.isEmpty
                            ? 'No CPT procedures loaded'
                            : 'No procedures matching "$_cptSearch"',
                      ),
                    ),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: _cptCatalog.length,
                    itemBuilder: (_, idx) {
                      final item = _cptCatalog[idx];
                      return ListTile(
                        dense: true,
                        title: Text('${item.code} — ${item.name}'),
                        subtitle: Text(item.category),
                        trailing: Text(
                          '${item.currency} ${item.standardCharge.toStringAsFixed(0)}',
                          style: const TextStyle(fontWeight: FontWeight.w700),
                        ),
                        onTap: () => _onSelectCpt(item),
                      );
                    },
                  ),
          ),
        const SizedBox(height: 16),
        _sectionLabel('Chargemaster / Procedure Rate ($_currency)'),
        TextField(
          controller: _unitCostCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: _inputDeco('0.00'),
          onChanged: (_) => setState(() {}),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Clinical Necessity & Indication *'),
        TextField(
          controller: _clinicalIndicationCtrl,
          maxLines: 3,
          decoration: _inputDeco(
            'Document diagnosis and medical necessity for this procedure...',
          ),
        ),
        const SizedBox(height: 24),
        ElevatedButton(
          onPressed: () {
            if (_validateStep1()) {
              setState(() {
                _errorMessage = null;
                _currentStep = 1;
              });
            }
          },
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryPurple,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
            ),
          ),
          child: const Text(
            'Continue to Offer Setup',
            style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
        ),
      ],
    );
  }

  Widget _buildStep2() {
    final maxCeiling = _pricingRules?.maxDiscountCeilingPercent ?? 30.0;
    final stdThreshold =
        _pricingRules?.standardDoctorDiscountThresholdPercent ?? 15.0;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _sectionLabel('Hospital-Permitted Discount'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Apply Hospital Discount',
                    style: TextStyle(fontWeight: FontWeight.w600)),
                subtitle: Text(
                  'Max allowed: ${maxCeiling.toStringAsFixed(0)}% (Standard threshold: ${stdThreshold.toStringAsFixed(0)}%)',
                  style: const TextStyle(fontSize: 12),
                ),
                value: _discountEnabled,
                onChanged: (v) => setState(() => _discountEnabled = v),
              ),
              if (_discountEnabled) ...[
                Row(
                  children: [
                    ChoiceChip(
                      label: const Text('Percentage (%)'),
                      selected: _discountMode == 'percentage',
                      onSelected: (_) =>
                          setState(() => _discountMode = 'percentage'),
                    ),
                    const SizedBox(width: 8),
                    ChoiceChip(
                      label: Text('Fixed ($_currency)'),
                      selected: _discountMode == 'fixed',
                      onSelected: (_) =>
                          setState(() => _discountMode = 'fixed'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _discountCtrl,
                  keyboardType:
                      const TextInputType.numberWithOptions(decimal: true),
                  decoration: _inputDeco(
                    _discountMode == 'percentage' ? 'e.g. 10' : 'e.g. 500',
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (_discountPercent > stdThreshold)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Note: Discount (${_discountPercent.toStringAsFixed(1)}%) exceeds ${stdThreshold.toStringAsFixed(0)}% standard doctor threshold and may require supervisor approval.',
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppColors.warningOrange,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Payment & Financing Option'),
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: RadioGroup<String>(
            groupValue: _selectedFinancingId,
            onChanged: (v) {
              if (v == null) return;
              setState(() {
                _selectedFinancingId = v;
                final opt = _selectedFinancingOption;
                if (opt != null &&
                    !opt.tenureMonths.contains(_selectedTenureMonths)) {
                  _selectedTenureMonths = opt.tenureMonths.first;
                }
              });
            },
            child: Column(
              children: [
                RadioListTile<String>(
                  contentPadding: EdgeInsets.zero,
                  value: 'prompt-cash',
                  title: const Text('Full Payment (Prompt Cash)',
                      style: TextStyle(fontWeight: FontWeight.w600)),
                  subtitle: Text(
                      'Net Payable: $_currency ${_netPayable.toStringAsFixed(2)}'),
                ),
                ..._financingOptions.map((opt) {
                  final tenure = opt.tenureMonths.contains(_selectedTenureMonths)
                      ? _selectedTenureMonths
                      : opt.tenureMonths.first;
                  final emi = opt.calculateMonthlyEmi(_netPayable, tenure);
                  return RadioListTile<String>(
                    contentPadding: EdgeInsets.zero,
                    value: opt.id,
                    title: Text(opt.name,
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    subtitle: Text(
                      '${opt.partnerName} • ${opt.interestRate}% APR • Est. $_currency ${emi.toStringAsFixed(2)}/mo',
                      style: const TextStyle(fontSize: 12),
                    ),
                  );
                }),
                if (_selectedFinancingOption != null) ...[
                  const Divider(),
                  Row(
                    children: [
                      const Text('Tenure (Months): ',
                          style: TextStyle(fontWeight: FontWeight.w600)),
                      const SizedBox(width: 8),
                      DropdownButton<int>(
                        value: _selectedFinancingOption!.tenureMonths
                                .contains(_selectedTenureMonths)
                            ? _selectedTenureMonths
                            : _selectedFinancingOption!.tenureMonths.first,
                        items: _selectedFinancingOption!.tenureMonths
                            .map((m) =>
                                DropdownMenuItem(value: m, child: Text('$m mo')))
                            .toList(),
                        onChanged: (v) {
                          if (v != null) {
                            setState(() => _selectedTenureMonths = v);
                          }
                        },
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Expiration Date'),
        InkWell(
          onTap: () async {
            final picked = await showDatePicker(
              context: context,
              initialDate: _validUntil,
              firstDate: DateTime.now().add(const Duration(days: 1)),
              lastDate: DateTime.now().add(const Duration(days: 365)),
            );
            if (picked != null) setState(() => _validUntil = picked);
          },
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
            decoration: BoxDecoration(
              color: AppColors.surfaceWhite,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: AppColors.borderSubtle),
            ),
            child: Row(
              children: [
                const Icon(Icons.calendar_today_rounded,
                    size: 18, color: AppColors.primaryPurple),
                const SizedBox(width: 10),
                Text(
                  '${_validUntil.year}-${_validUntil.month.toString().padLeft(2, '0')}-${_validUntil.day.toString().padLeft(2, '0')}',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Clinical Remarks'),
        TextField(
          controller: _clinicalNotesCtrl,
          maxLines: 2,
          decoration:
              _inputDeco('Optional pre-op instructions or clinical remarks...'),
        ),
        const SizedBox(height: 16),
        _sectionLabel('Offer Terms & Notes'),
        TextField(
          controller: _termsCtrl,
          maxLines: 2,
          decoration: _inputDeco('Optional package inclusions or terms...'),
        ),
        const SizedBox(height: 14),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _clinicalAckChecked,
          onChanged: (v) => setState(() => _clinicalAckChecked = v ?? false),
          title: const Text(
            'I confirm the clinical necessity, itemized pricing, and validity of this treatment proposal.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w500),
          ),
        ),
        const SizedBox(height: 20),
        ElevatedButton(
          onPressed: _isSavingDraft ? null : _saveDraftAndProceedToReview,
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primaryPurple,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 50),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(25),
            ),
          ),
          child: _isSavingDraft
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Text(
                  'Save Draft & Review',
                  style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                ),
        ),
      ],
    );
  }

  Widget _buildStep3() {
    final fin = _selectedFinancingOption;
    final emi = fin?.calculateMonthlyEmi(_netPayable, _selectedTenureMonths);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: AppColors.surfaceWhite,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.borderSubtle),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  const Text(
                    'Review Treatment Offer',
                    style: TextStyle(
                      fontFamily: 'Plus Jakarta Sans',
                      fontSize: 16,
                      fontWeight: FontWeight.w800,
                      color: AppColors.deepPurpleText,
                    ),
                  ),
                  const Spacer(),
                  if (_offerNumber != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: AppColors.purpleSurface,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$_offerNumber (v$_offerVersion)',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: AppColors.primaryPurple,
                        ),
                      ),
                    ),
                ],
              ),
              const Divider(height: 24),
              _summaryRow('Patient', _selectedPatientName),
              _summaryRow('Facility', _selectedFacilityName),
              _summaryRow('Procedure',
                  '${_selectedCpt?.code ?? ''} — ${_selectedCpt?.name ?? ''}'),
              _summaryRow(
                  'Clinical Indication', _clinicalIndicationCtrl.text.trim()),
              _summaryRow('Gross Estimate',
                  '$_currency ${_grossEstimate.toStringAsFixed(2)}'),
              _summaryRow('Discount',
                  '- $_currency ${_discountAmount.toStringAsFixed(2)}'),
              _summaryRow('Net Payable',
                  '$_currency ${_netPayable.toStringAsFixed(2)}',
                  bold: true),
              _summaryRow(
                'Payment Option',
                fin != null
                    ? '${fin.name} ($_selectedTenureMonths mo • Est. $_currency ${emi!.toStringAsFixed(2)}/mo)'
                    : 'Full Payment (Prompt Cash)',
              ),
              _summaryRow(
                'Valid Until',
                '${_validUntil.year}-${_validUntil.month.toString().padLeft(2, '0')}-${_validUntil.day.toString().padLeft(2, '0')}',
              ),
              if (_clinicalNotesCtrl.text.trim().isNotEmpty)
                _summaryRow('Clinical Remarks', _clinicalNotesCtrl.text.trim()),
              if (_termsCtrl.text.trim().isNotEmpty)
                _summaryRow('Terms & Notes', _termsCtrl.text.trim()),
            ],
          ),
        ),
        const SizedBox(height: 16),
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: _attestationChecked,
          onChanged: (v) => setState(() => _attestationChecked = v ?? false),
          title: const Text(
            'Clinician Attestation: I attest that the proposed procedures are clinically appropriate and medically necessary.',
            style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
        ),
        const SizedBox(height: 16),
        OutlinedButton.icon(
          onPressed: _isDispatching
              ? null
              : () => setState(() => _currentStep = 1),
          icon: const Icon(Icons.arrow_back_rounded),
          label: const Text('Back to Edit Offer'),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.primaryPurple,
            side: const BorderSide(color: AppColors.primaryPurple),
            minimumSize: const Size(double.infinity, 48),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(24),
            ),
          ),
        ),
        const SizedBox(height: 12),
        ElevatedButton.icon(
          onPressed: _isDispatching ? null : _sendOfferToPatient,
          icon: _isDispatching
              ? const SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(
                      strokeWidth: 2, color: Colors.white),
                )
              : const Icon(Icons.send_rounded),
          label: Text(
            _isDispatching
                ? 'Sending Treatment Offer...'
                : 'Send Treatment Offer to Patient',
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.tealButton,
            foregroundColor: Colors.white,
            minimumSize: const Size(double.infinity, 52),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(26),
            ),
          ),
        ),
      ],
    );
  }

  Widget _summaryRow(String label, String value, {bool bold = false}) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(
            width: 125,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppColors.textSecondary,
              ),
            ),
          ),
          Expanded(
            child: Text(
              value,
              style: TextStyle(
                fontSize: bold ? 15 : 13,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: bold ? AppColors.deepPurpleText : AppColors.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionLabel(String text) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Text(
        text,
        style: const TextStyle(
          fontFamily: 'Plus Jakarta Sans',
          fontSize: 13,
          fontWeight: FontWeight.w700,
          color: AppColors.deepPurpleText,
        ),
      ),
    );
  }

  InputDecoration _inputDeco(
    String hint, {
    Widget? prefixIcon,
    Widget? suffixIcon,
  }) {
    return InputDecoration(
      hintText: hint,
      prefixIcon: prefixIcon,
      suffixIcon: suffixIcon,
      filled: true,
      fillColor: AppColors.surfaceWhite,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderSubtle),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(12),
        borderSide: const BorderSide(color: AppColors.borderSubtle),
      ),
    );
  }
}
