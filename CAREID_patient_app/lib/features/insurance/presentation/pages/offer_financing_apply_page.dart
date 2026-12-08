import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../data/financing_api_service.dart';
import '../../data/treatment_offer_api_service.dart';

class OfferFinancingApplyPage extends StatefulWidget {
  final PatientTreatmentOffer? offer;
  final FinancingApplicationItem? existingApplication;
  final FinancingApiService? apiServiceForTesting;
  final List<FinancingOptionItem>? initialOptionsForTesting;

  const OfferFinancingApplyPage({
    super.key,
    this.offer,
    this.existingApplication,
    this.apiServiceForTesting,
    this.initialOptionsForTesting,
  });

  @override
  State<OfferFinancingApplyPage> createState() =>
      _OfferFinancingApplyPageState();
}

class _OfferFinancingApplyPageState extends State<OfferFinancingApplyPage> {
  static const Color _purple = Color(0xFF28006D);
  static const Color _purpleMid = Color(0xFF3F1D8B);
  static const Color _turquoise = Color(0xFF00696B);
  static const Color _bg = Color(0xFFF8F9FF);

  PatientTreatmentOffer? _offer;
  FinancingApplicationItem? _existingApplication;
  bool _didInitArgs = false;

  bool _isLoadingOptions = false;
  bool _isSubmitting = false;
  String? _loadError;
  String? _submitError;
  bool _duplicateBlocked = false;

  List<FinancingOptionItem> _options = [];
  FinancingOptionItem? _selectedOption;
  int _selectedTenureMonths = 12;

  final TextEditingController _monthlyIncomeController =
      TextEditingController();
  final TextEditingController _panController = TextEditingController();
  final TextEditingController _notesController = TextEditingController();
  String? _employmentType;

  static const List<Map<String, String>> _employmentTypes = [
    {'value': 'SALARIED', 'label': 'Salaried'},
    {'value': 'SELF_EMPLOYED', 'label': 'Self-Employed'},
    {'value': 'BUSINESS', 'label': 'Business Owner'},
    {'value': 'OTHER', 'label': 'Other'},
  ];

  FinancingApiService get _api =>
      widget.apiServiceForTesting ?? FinancingApiService.instance;

  @override
  void initState() {
    super.initState();
    _offer = widget.offer;
    _existingApplication = widget.existingApplication;
    if (_offer != null) {
      _selectedTenureMonths = _offer!.recommendedTenureMonths ?? 12;
    }
    if (_existingApplication != null &&
        _existingApplication!.isActiveOrApproved) {
      _duplicateBlocked = true;
    }
    if (widget.initialOptionsForTesting != null) {
      _applyLoadedOptions(widget.initialOptionsForTesting!);
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_didInitArgs) return;
    _didInitArgs = true;

    final args = ModalRoute.of(context)?.settings.arguments;
    if (_offer == null) {
      if (args is PatientTreatmentOffer) {
        _offer = args;
      } else if (args is Map) {
        if (args['offer'] is PatientTreatmentOffer) {
          _offer = args['offer'] as PatientTreatmentOffer;
        }
        if (_existingApplication == null &&
            args['existingApplication'] is FinancingApplicationItem) {
          _existingApplication =
              args['existingApplication'] as FinancingApplicationItem;
        }
      }
      if (_offer != null) {
        _selectedTenureMonths = _offer!.recommendedTenureMonths ?? 12;
      }
      if (_existingApplication != null &&
          _existingApplication!.isActiveOrApproved) {
        _duplicateBlocked = true;
      }
    }

    if (widget.initialOptionsForTesting == null && _offer != null) {
      _loadOptions();
    }
  }

  @override
  void dispose() {
    _monthlyIncomeController.dispose();
    _panController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  void _applyLoadedOptions(List<FinancingOptionItem> allOptions) {
    final offer = _offer;
    final amount = offer?.netPayable ?? 0.0;
    final eligible = allOptions.where((o) => o.supportsAmount(amount)).toList();
    final list = eligible.isNotEmpty ? eligible : allOptions;

    FinancingOptionItem? initialOption = list.isNotEmpty ? list.first : null;
    int initialTenure = offer?.recommendedTenureMonths ?? 12;
    if (initialOption != null && initialOption.tenureMonths.isNotEmpty) {
      if (!initialOption.tenureMonths.contains(initialTenure)) {
        initialTenure = initialOption.tenureMonths.first;
      }
    }

    setState(() {
      _options = list;
      _selectedOption = initialOption;
      _selectedTenureMonths = initialTenure;
      _isLoadingOptions = false;
      _loadError = null;
    });
  }

  Future<void> _loadOptions() async {
    setState(() {
      _isLoadingOptions = true;
      _loadError = null;
    });
    try {
      final loaded = await _api.getFinancingOptions();
      if (!mounted) return;
      _applyLoadedOptions(loaded);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isLoadingOptions = false;
        _loadError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  void _onSelectOption(FinancingOptionItem option) {
    final preferred = _offer?.recommendedTenureMonths ?? 12;
    final nextTenure = option.tenureMonths.contains(preferred)
        ? preferred
        : (option.tenureMonths.contains(_selectedTenureMonths)
            ? _selectedTenureMonths
            : (option.tenureMonths.isNotEmpty
                ? option.tenureMonths.first
                : preferred));
    setState(() {
      _selectedOption = option;
      _selectedTenureMonths = nextTenure;
    });
  }

  double _estimateMonthlyEmi(FinancingOptionItem option, int tenure) {
    final offer = _offer;
    if (offer == null || tenure <= 0) return 0.0;
    final principal = offer.netPayable;
    if (option.interestRate <= 0) {
      return principal / tenure;
    }
    final monthlyRate = (option.interestRate / 100) / 12;
    final totalWithSimpleInterest =
        principal * (1 + monthlyRate * tenure);
    return totalWithSimpleInterest / tenure;
  }

  Future<void> _submitApplication() async {
    final offer = _offer;
    final option = _selectedOption;
    if (offer == null || option == null || _isSubmitting || _duplicateBlocked) {
      return;
    }

    double? monthlyIncome;
    final rawIncome = _monthlyIncomeController.text.trim();
    if (rawIncome.isNotEmpty) {
      monthlyIncome = double.tryParse(rawIncome);
      if (monthlyIncome == null || monthlyIncome < 0) {
        setState(() {
          _submitError = 'Please enter a valid monthly income amount.';
        });
        return;
      }
    }

    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final created = await _api.applyForFinancing(
        optionId: option.id,
        treatmentOfferId: offer.id,
        treatmentName: offer.procedureName,
        requestedAmount: offer.netPayable,
        tenureMonths: _selectedTenureMonths,
        monthlyIncome: monthlyIncome,
        employmentType: _employmentType,
        panOrNationalId: _panController.text.trim().isEmpty
            ? null
            : _panController.text.trim(),
        notes: _notesController.text.trim().isEmpty
            ? null
            : _notesController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(created);
    } on FinancingApiException catch (e) {
      if (!mounted) return;
      if (e.isConflict) {
        FinancingApplicationItem? existing;
        try {
          final apps = await _api.getMyFinancingApplications();
          for (final app in apps) {
            if (app.treatmentOfferId == offer.id && !app.isRejected) {
              existing = app;
              break;
            }
          }
        } catch (_) {}
        if (!mounted) return;
        setState(() {
          _isSubmitting = false;
          _duplicateBlocked = true;
          _existingApplication = existing ?? _existingApplication;
          _submitError = e.message.isNotEmpty
              ? e.message
              : 'A financing application already exists for this treatment offer.';
        });
      } else {
        setState(() {
          _isSubmitting = false;
          _submitError = e.message;
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final offer = _offer;
    return Scaffold(
      backgroundColor: _bg,
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(
              child: offer == null
                  ? _buildMissingOfferState()
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          _buildOfferSummaryCard(offer),
                          if (_duplicateBlocked) ...[
                            const SizedBox(height: 14),
                            _buildConflictBanner(),
                          ],
                          if (_submitError != null && !_duplicateBlocked) ...[
                            const SizedBox(height: 14),
                            _buildErrorBanner(_submitError!),
                          ],
                          const SizedBox(height: 18),
                          _buildSectionTitle('Choose Financing Package'),
                          const SizedBox(height: 10),
                          _buildOptionsSection(offer),
                          if (_selectedOption != null) ...[
                            const SizedBox(height: 18),
                            _buildSectionTitle('Select Repayment Tenure'),
                            const SizedBox(height: 10),
                            _buildTenureSelector(_selectedOption!, offer),
                          ],
                          const SizedBox(height: 18),
                          _buildSectionTitle('Applicant Details (Optional)'),
                          const SizedBox(height: 10),
                          _buildOptionalDetailsCard(),
                          const SizedBox(height: 24),
                          _buildSubmitButton(),
                          const SizedBox(height: 24),
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildTopBar(BuildContext context) {
    return Container(
      height: 64,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: _bg.withOpacity(0.95),
        border: Border(
          bottom: BorderSide(color: _purple.withOpacity(0.06)),
        ),
      ),
      child: Row(
        children: [
          InkWell(
            onTap: () => Navigator.of(context).pop(_existingApplication),
            borderRadius: BorderRadius.circular(9999),
            child: Container(
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: Colors.white,
                shape: BoxShape.circle,
                border: Border.all(color: _purple.withOpacity(0.08)),
              ),
              child: const Icon(
                Icons.arrow_back_ios_new_rounded,
                size: 16,
                color: _purple,
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'Apply for Financing',
              style: GoogleFonts.plusJakartaSans(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: _purple,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMissingOfferState() {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Text(
          'No treatment offer was provided for financing application.',
          textAlign: TextAlign.center,
          style: GoogleFonts.plusJakartaSans(
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: const Color(0xFF494552),
          ),
        ),
      ),
    );
  }

  Widget _buildOfferSummaryCard(PatientTreatmentOffer offer) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [_purple, _purpleMid],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: _purple.withOpacity(0.18),
            blurRadius: 14,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white.withOpacity(0.16),
                  borderRadius: BorderRadius.circular(9999),
                ),
                child: Text(
                  offer.offerNumber,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    color: Colors.white,
                  ),
                ),
              ),
              const Spacer(),
              Text(
                '${offer.currency} ${offer.netPayable.toStringAsFixed(2)}',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                  color: Colors.white,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            offer.procedureName,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${offer.facilityName} • ${offer.doctorName}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              color: Colors.white.withOpacity(0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildConflictBanner() {
    final app = _existingApplication;
    final details = app != null
        ? 'Application ${app.applicationNumber.isNotEmpty ? app.applicationNumber : app.id} (${app.displayStatusLabel}) is already active for this offer.'
        : (_submitError ??
            'A financing application has already been submitted for this treatment offer.');
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFFBEB),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCD34D)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(Icons.info_outline_rounded,
                  color: Color(0xFFB45309), size: 18),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Existing Financing Application',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF92400E),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            details,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 12.5,
              color: const Color(0xFF92400E),
            ),
          ),
          if (app != null) ...[
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(app),
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                foregroundColor: _purple,
              ),
              child: const Text('Return to Offer Details'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildErrorBanner(String message) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFEF2F2),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFCA5A5)),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline_rounded,
              color: Color(0xFFB91C1C), size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: const Color(0xFFB91C1C),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTitle(String title) {
    return Text(
      title,
      style: GoogleFonts.plusJakartaSans(
        fontSize: 15,
        fontWeight: FontWeight.w800,
        color: const Color(0xFF0B1C30),
      ),
    );
  }

  Widget _buildOptionsSection(PatientTreatmentOffer offer) {
    if (_isLoadingOptions) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 24),
        child: Center(child: CircularProgressIndicator(color: _purple)),
      );
    }

    if (_loadError != null) {
      return Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: const Color(0xFFFEF2F2),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFFCA5A5)),
        ),
        child: Row(
          children: [
            Expanded(
              child: Text(
                _loadError!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
            TextButton(
              onPressed: _loadOptions,
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (_options.isEmpty) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Text(
          'No financing packages are currently available.',
          style: GoogleFonts.plusJakartaSans(
            fontSize: 13,
            color: const Color(0xFF64748B),
          ),
        ),
      );
    }

    return Column(
      children: _options.map((option) {
        final isSelected = _selectedOption?.id == option.id;
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: InkWell(
            onTap: _duplicateBlocked ? null : () => _onSelectOption(option),
            borderRadius: BorderRadius.circular(16),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(
                  color: isSelected ? _purple : const Color(0xFFE2E8F0),
                  width: isSelected ? 2 : 1,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _purple.withOpacity(0.04),
                    blurRadius: 10,
                    offset: const Offset(0, 4),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          option.name.isNotEmpty
                              ? option.name
                              : option.partnerName,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: _purple,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _turquoise.withOpacity(0.1),
                          borderRadius: BorderRadius.circular(9999),
                        ),
                        child: Text(
                          '${option.interestRate.toStringAsFixed(1)}% APR',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: _turquoise,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    option.partnerName,
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF494552),
                    ),
                  ),
                  if (option.description.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(
                      option.description,
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        color: const Color(0xFF64748B),
                      ),
                    ),
                  ],
                  const SizedBox(height: 8),
                  Text(
                    'Processing fee: ${option.processingFee.toStringAsFixed(1)}% • Tenures: ${option.tenureMonths.join(', ')} mo',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _buildTenureSelector(
    FinancingOptionItem option,
    PatientTreatmentOffer offer,
  ) {
    final tenures = option.tenureMonths.isNotEmpty
        ? option.tenureMonths
        : [offer.recommendedTenureMonths ?? 12];
    final emi = _estimateMonthlyEmi(option, _selectedTenureMonths);

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: tenures.map((months) {
              final selected = _selectedTenureMonths == months;
              return ChoiceChip(
                label: Text('$months mo'),
                selected: selected,
                selectedColor: _purple,
                labelStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : _purple,
                ),
                onSelected: _duplicateBlocked
                    ? null
                    : (_) => setState(() => _selectedTenureMonths = months),
              );
            }).toList(),
          ),
          const SizedBox(height: 12),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(
                'Estimated Monthly EMI',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  color: const Color(0xFF494552),
                ),
              ),
              Text(
                '${offer.currency} ${emi.toStringAsFixed(2)}/mo',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                  color: _turquoise,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildOptionalDetailsCard() {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        children: [
          TextField(
            controller: _monthlyIncomeController,
            enabled: !_duplicateBlocked,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            decoration: InputDecoration(
              labelText: 'Monthly Income (Optional)',
              hintText: 'e.g. 5000',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          DropdownButtonFormField<String>(
            value: _employmentType,
            decoration: InputDecoration(
              labelText: 'Employment Type (Optional)',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            items: _employmentTypes
                .map(
                  (e) => DropdownMenuItem<String>(
                    value: e['value'],
                    child: Text(e['label']!),
                  ),
                )
                .toList(),
            onChanged: _duplicateBlocked
                ? null
                : (val) => setState(() => _employmentType = val),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _panController,
            enabled: !_duplicateBlocked,
            textCapitalization: TextCapitalization.characters,
            decoration: InputDecoration(
              labelText: 'National ID / PAN (Optional)',
              hintText: 'e.g. ABCDE1234F',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            controller: _notesController,
            enabled: !_duplicateBlocked,
            maxLines: 2,
            decoration: InputDecoration(
              labelText: 'Additional Notes (Optional)',
              hintText: 'Any remarks for underwriting review',
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSubmitButton() {
    final canSubmit =
        _selectedOption != null && !_isSubmitting && !_duplicateBlocked;

    return SizedBox(
      width: double.infinity,
      height: 52,
      child: ElevatedButton(
        onPressed: canSubmit ? _submitApplication : null,
        style: ElevatedButton.styleFrom(
          padding: EdgeInsets.zero,
          disabledBackgroundColor: const Color(0xFFCBD5E1),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(9999),
          ),
          elevation: canSubmit ? 4 : 0,
        ),
        child: Ink(
          decoration: BoxDecoration(
            gradient: canSubmit
                ? const LinearGradient(
                    colors: [Color(0xFFA44CFF), Color(0xFF5B14B8)],
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                  )
                : null,
            borderRadius: BorderRadius.circular(9999),
          ),
          child: Container(
            alignment: Alignment.center,
            child: _isSubmitting
                ? const SizedBox(
                    width: 22,
                    height: 22,
                    child: CircularProgressIndicator(
                      strokeWidth: 2.2,
                      color: Colors.white,
                    ),
                  )
                : Text(
                    'Submit Financing Application',
                    style: GoogleFonts.plusJakartaSans(
                      fontWeight: FontWeight.w700,
                      fontSize: 15,
                      color: canSubmit ? Colors.white : const Color(0xFF64748B),
                    ),
                  ),
          ),
        ),
      ),
    );
  }
}
