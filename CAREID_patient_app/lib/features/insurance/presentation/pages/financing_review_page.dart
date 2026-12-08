import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../data/financing_api_service.dart';
import '../widgets/financing_step_widgets.dart';

/// Financing Calculation & Review Page.
/// Displays server-validated itemized breakdown, distinguishes estimated terms
/// from confirmed acceptance, requires explicit patient confirmation, and
/// supports idempotent acceptance or exploring alternative packages.
class FinancingReviewPage extends StatefulWidget {
  final FinancingCalculationResult? calculation;

  const FinancingReviewPage({super.key, this.calculation});

  @override
  State<FinancingReviewPage> createState() => _FinancingReviewPageState();
}

class _FinancingReviewPageState extends State<FinancingReviewPage> {
  final FinancingApiService _api = FinancingApiService.instance;
  late final String _idempotencyKey =
      'fin-${DateTime.now().microsecondsSinceEpoch}';

  bool _confirmed = false;
  bool _isSubmitting = false;
  String? _submitError;

  FinancingCalculationResult? get _calc {
    if (widget.calculation != null) return widget.calculation;
    final args = ModalRoute.of(context)?.settings.arguments;
    return args is FinancingCalculationResult ? args : null;
  }

  Future<void> _handleAccept(FinancingCalculationResult calc) async {
    if (!_confirmed || _isSubmitting) return;
    setState(() {
      _isSubmitting = true;
      _submitError = null;
    });

    try {
      final agreement = await _api.acceptAgreement(
        procedureCode: calc.procedureCode,
        facilityId: calc.facilityId,
        packageId: calc.packageId,
        tenureMonths: calc.breakdown.tenureMonths,
        offerId: calc.offerId,
        idempotencyKey: _idempotencyKey,
      );
      if (!mounted) return;
      setState(() => _isSubmitting = false);
      await Navigator.of(context).pushReplacementNamed(
        AppRoutes.offerAcceptedConfirmation,
        arguments: agreement,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _isSubmitting = false;
        _submitError = e.toString().replaceFirst('Exception: ', '');
      });
    }
  }

  String _fmt(String cur, double val) => '$cur ${val.toStringAsFixed(2)}';

  @override
  Widget build(BuildContext context) {
    final calc = _calc;
    if (calc == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Financing Review')),
        body: const Center(
          child: Text('No financing calculation data provided.'),
        ),
      );
    }

    final b = calc.breakdown;
    final cur = b.currency;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        child: Column(
          children: [
            _buildTopBar(context),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildEstimatedNotice(calc),
                    const SizedBox(height: 14),
                    _buildSectionCard(
                      'Procedure & Facility',
                      [
                        _row('Procedure', calc.procedureName),
                        _row('Procedure / CPT Code', calc.procedureCode),
                        _row('Facility', calc.facilityName),
                        _row('Financing Provider', calc.financingProvider),
                        _row('Financing Package',
                            '${calc.packageName} (${calc.packageCode})'),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSectionCard(
                      'Charges & Discounts ($cur)',
                      [
                        _row('Standard Procedure Charge',
                            _fmt(cur, b.standardCharge)),
                        _row(
                          calc.isOverrideApplied
                              ? 'Facility-Adjusted Charge (Override)'
                              : 'Facility-Adjusted Charge',
                          _fmt(cur, b.facilityAdjustedCharge),
                        ),
                        _row(
                          calc.offerNumber != null
                              ? 'Offer Discount (${calc.offerNumber})'
                              : 'Applicable Offer Discount',
                          '-${_fmt(cur, b.offerDiscountAmount)}',
                        ),
                        _row('Discounted Treatment Cost',
                            _fmt(cur, b.discountedTreatmentCost),
                            bold: true),
                      ],
                    ),
                    const SizedBox(height: 12),
                    _buildSectionCard(
                      'Financing & Repayment Terms',
                      [
                        _row('APR', '${b.apr.toStringAsFixed(2)}%'),
                        _row('Repayment Tenure', '${b.tenureMonths} months'),
                        _row(
                          'Down Payment (${b.downPaymentPercent.toStringAsFixed(0)}%)',
                          _fmt(cur, b.downPaymentAmount),
                        ),
                        _row('Processing Fee', _fmt(cur, b.processingFee)),
                        _row('Financed Principal',
                            _fmt(cur, b.financedPrincipal)),
                        _row(
                          'Estimated Monthly Installment',
                          _fmt(cur, b.estimatedMonthlyInstallment),
                          bold: true,
                        ),
                        _row('Total Financing Interest',
                            _fmt(cur, b.totalFinancingInterest)),
                        _row('Total Repayment', _fmt(cur, b.totalRepayment)),
                        _row(
                          'Total Patient Payable ($cur)',
                          _fmt(cur, b.totalPatientPayable),
                          bold: true,
                          highlight: true,
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Material(
                      color: Colors.white,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                        side: const BorderSide(color: Color(0xFFE2E8F0)),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        child: CheckboxListTile(
                          value: _confirmed,
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          activeColor: const Color(0xFF28006D),
                          title: Text(
                            'I confirm and accept the itemized estimated financing terms above.',
                            style: GoogleFonts.plusJakartaSans(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: const Color(0xFF0B1C30),
                            ),
                          ),
                          onChanged: _isSubmitting
                              ? null
                              : (val) =>
                                  setState(() => _confirmed = val == true),
                        ),
                      ),
                    ),
                    if (_submitError != null) ...[
                      const SizedBox(height: 12),
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFEF2F2),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: const Color(0xFFFCA5A5)),
                        ),
                        child: Text(
                          _submitError!,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 12.5,
                            color: const Color(0xFFB91C1C),
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    SizedBox(
                      width: double.infinity,
                      height: 50,
                      child: ElevatedButton(
                        onPressed: (!_confirmed || _isSubmitting)
                            ? null
                            : () => _handleAccept(calc),
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFF28006D),
                          foregroundColor: Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: _isSubmitting
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                'Accept Offer',
                                style: GoogleFonts.plusJakartaSans(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                      ),
                    ),
                    const SizedBox(height: 10),
                    SizedBox(
                      width: double.infinity,
                      height: 46,
                      child: OutlinedButton(
                        onPressed: _isSubmitting
                            ? null
                            : () => Navigator.of(context).pop(),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: const Color(0xFF28006D),
                          side: const BorderSide(color: Color(0xFF28006D)),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        child: Text(
                          'Explore Alternative Financing Options',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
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

  Widget _buildTopBar(BuildContext context) {
    return const FinancingStepAppBar(
      title: 'Review Calculation',
      subtitle: 'Verify itemized terms before accepting',
      currentStep: 4,
    );
  }

  Widget _buildEstimatedNotice(FinancingCalculationResult calc) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFDCE9FF),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'ESTIMATED FINANCING TERMS',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 10.5,
              fontWeight: FontWeight.w800,
              letterSpacing: 0.6,
              color: const Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            calc.disclaimer,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              color: const Color(0xFF0B1C30),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionCard(String title, List<Widget> rows) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: GoogleFonts.plusJakartaSans(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: const Color(0xFF28006D),
            ),
          ),
          const SizedBox(height: 10),
          ...rows,
        ],
      ),
    );
  }

  Widget _row(
    String label,
    String value, {
    bool bold = false,
    bool highlight = false,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: GoogleFonts.plusJakartaSans(
                fontSize: 12.5,
                fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
                color: const Color(0xFF494552),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: GoogleFonts.plusJakartaSans(
                fontSize: bold ? 13.5 : 12.5,
                fontWeight: bold ? FontWeight.w800 : FontWeight.w600,
                color: highlight
                    ? const Color(0xFF28006D)
                    : const Color(0xFF0B1C30),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
