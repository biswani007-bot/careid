import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../data/financing_api_service.dart';
import '../state/financing_flow_controller.dart';
import '../widgets/financing_step_widgets.dart';

/// Screen 3 (Step 3 of 4) — Select Financing Package, Tenure & Applicable Offer.
class FinancingSelectPackagePage extends StatefulWidget {
  final FinancingFlowController? controller;

  const FinancingSelectPackagePage({super.key, this.controller});

  @override
  State<FinancingSelectPackagePage> createState() =>
      _FinancingSelectPackagePageState();
}

class _FinancingSelectPackagePageState
    extends State<FinancingSelectPackagePage> {
  FinancingFlowController? _attachedController;
  String? _lastTriggeredCalcKey;

  FinancingFlowController? get _controller {
    if (widget.controller != null) return widget.controller;
    final args = ModalRoute.of(context)?.settings.arguments;
    return args is FinancingFlowController ? args : null;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final ctrl = _controller;
    if (ctrl != null && ctrl != _attachedController) {
      _attachedController?.removeListener(_onStateChanged);
      _attachedController = ctrl;
      ctrl.addListener(_onStateChanged);
      ctrl.ensureDefaultPackageSelected();
      _triggerPreviewCalculation(ctrl);
    }
  }

  void _onStateChanged() {
    if (!mounted) return;
    setState(() {});
    final ctrl = _attachedController;
    if (ctrl != null) {
      _triggerPreviewCalculation(ctrl);
    }
  }

  void _triggerPreviewCalculation(FinancingFlowController ctrl) {
    final proc = ctrl.selectedProcedure;
    final fac = ctrl.selectedFacility;
    final pkg = ctrl.selectedPackage;
    final tenure = ctrl.selectedTenure;
    if (proc == null || fac == null || pkg == null || tenure == null) return;
    final key =
        '${proc.code}|${fac.id}|${pkg.id}|$tenure|${ctrl.selectedOffer?.id ?? ''}';
    if (_lastTriggeredCalcKey == key) return;
    _lastTriggeredCalcKey = key;
    if (ctrl.currentCalculation == null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) ctrl.calculateSelectedPlan();
      });
    }
  }

  @override
  void dispose() {
    _attachedController?.removeListener(_onStateChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null ||
        ctrl.catalogue == null ||
        ctrl.selectedProcedure == null ||
        ctrl.selectedFacility == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        body: SafeArea(
          child: Column(
            children: [
              const FinancingStepAppBar(
                title: 'Select Financing Package',
                subtitle: 'Choose repayment terms',
                currentStep: 3,
              ),
              const Expanded(
                child: FinancingEmptyState(
                  icon: Icons.account_balance_wallet_outlined,
                  title: 'Missing Procedure or Facility',
                  subtitle: 'Please select a procedure and facility first.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final catalogue = ctrl.catalogue!;
    final proc = ctrl.selectedProcedure!;
    final fac = ctrl.selectedFacility!;
    final effectiveCharge = catalogue.effectiveChargeFor(proc, fac);
    final effectiveCurrency = catalogue.effectiveCurrencyFor(proc, fac);
    final eligiblePackages = catalogue.eligiblePackagesFor(fac);
    final eligibleOffers =
        catalogue.eligibleOffersFor(fac, effectiveCurrency);
    final preview = ctrl.currentCalculation;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const FinancingStepAppBar(
              title: 'Select Financing Package',
              subtitle: 'Compare APR, down payment & monthly EMI',
              currentStep: 3,
            ),
            Expanded(
              child: SingleChildScrollView(
                physics: const BouncingScrollPhysics(),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _buildContextSummaryCard(
                        proc, fac, effectiveCurrency, effectiveCharge),
                    const SizedBox(height: 14),
                    _buildPreviewCard(ctrl, preview),
                    const SizedBox(height: 16),
                    Text(
                      'Active Financing Packages',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 14,
                        fontWeight: FontWeight.w700,
                        color: const Color(0xFF0B1C30),
                      ),
                    ),
                    const SizedBox(height: 8),
                    if (eligiblePackages.isEmpty)
                      const FinancingEmptyState(
                        icon: Icons.credit_card_off_rounded,
                        title: 'No Eligible Packages',
                        subtitle:
                            'No active financing packages are available for this facility.',
                      )
                    else
                      ...eligiblePackages.map(
                        (pkg) => _buildPackageCard(
                          ctrl,
                          pkg,
                          effectiveCurrency,
                          effectiveCharge,
                        ),
                      ),
                    if (eligibleOffers.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Text(
                        'Applicable Offers (Optional)',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          ChoiceChip(
                            label: const Text('No Offer'),
                            selected: ctrl.selectedOffer == null,
                            onSelected: (_) => ctrl.selectOffer(null),
                          ),
                          ...eligibleOffers.map((offer) {
                            final sel = ctrl.selectedOffer?.id == offer.id;
                            return ChoiceChip(
                              label: Text(
                                '${offer.offerNumber} (-${FinancingFlowController.formatMoney(offer.currency, offer.discountAmount)})',
                              ),
                              selected: sel,
                              onSelected: (_) => ctrl.selectOffer(offer),
                            );
                          }),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: FinancingStickyBottomCta(
        label: 'Review Calculation',
        isLoading: ctrl.isCalculating && preview == null,
        helperText: preview != null
            ? 'Est. Monthly: ${FinancingFlowController.formatMoney(preview.breakdown.currency, preview.breakdown.estimatedMonthlyInstallment)} • ${preview.breakdown.tenureMonths} mo'
            : null,
        onPressed: (ctrl.selectedPackage == null || ctrl.selectedTenure == null)
            ? null
            : () async {
                final result = preview ?? await ctrl.calculateSelectedPlan();
                if (!context.mounted || result == null) return;
                await Navigator.of(context).pushNamed(
                  AppRoutes.financingReview,
                  arguments: result,
                );
              },
      ),
    );
  }

  Widget _buildContextSummaryCard(
    ProcedureCatalogueItem proc,
    FinancingFacilityItem fac,
    String currency,
    double effectiveCharge,
  ) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF28006D).withValues(alpha: 0.14),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  '${proc.name} (${proc.code})',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0B1C30),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                FinancingFlowController.formatMoney(currency, effectiveCharge),
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                  color: const Color(0xFF28006D),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              const Icon(Icons.local_hospital_rounded,
                  size: 14, color: Color(0xFF00696B)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${fac.name} • ${fac.city}, ${fac.state}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    color: const Color(0xFF494552),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPreviewCard(
    FinancingFlowController ctrl,
    FinancingCalculationResult? preview,
  ) {
    if (ctrl.isCalculating && preview == null) {
      return Container(
        width: double.infinity,
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            colors: [Color(0xFF28006D), Color(0xFF4A148C)],
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
          ),
          borderRadius: BorderRadius.circular(16),
        ),
        child: Row(
          children: [
            const SizedBox(
              width: 20,
              height: 20,
              child: CircularProgressIndicator(
                  strokeWidth: 2.2, color: Colors.white),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Text(
                'Calculating live monthly installment preview...',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (ctrl.calculationError != null && preview == null) {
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
            Expanded(
              child: Text(
                ctrl.calculationError!,
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  color: const Color(0xFFB91C1C),
                ),
              ),
            ),
            TextButton(
              onPressed: () => ctrl.calculateSelectedPlan(forceRefresh: true),
              child: const Text('Retry'),
            ),
          ],
        ),
      );
    }

    if (preview == null) return const SizedBox.shrink();

    final b = preview.breakdown;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          colors: [Color(0xFF28006D), Color(0xFF3F1D8B)],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [
          BoxShadow(
            color: Color(0x2828006D),
            blurRadius: 14,
            offset: Offset(0, 6),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Text(
                  'ESTIMATED MONTHLY INSTALLMENT',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.7,
                    color: const Color(0xFF56F5F8),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Text(
                '${b.tenureMonths} months',
                style: GoogleFonts.plusJakartaSans(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w700,
                  color: Colors.white70,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            '${FinancingFlowController.formatMoney(b.currency, b.estimatedMonthlyInstallment)} / mo',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: Colors.white,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Down Payment: ${FinancingFlowController.formatMoney(b.currency, b.downPaymentAmount)} • Total Interest: ${FinancingFlowController.formatMoney(b.currency, b.totalFinancingInterest)}',
            style: GoogleFonts.plusJakartaSans(
              fontSize: 11.5,
              color: Colors.white.withValues(alpha: 0.85),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildPackageCard(
    FinancingFlowController ctrl,
    FinancingPackageItem pkg,
    String currency,
    double effectiveCharge,
  ) {
    final isSelected = ctrl.selectedPackage?.id == pkg.id;
    final estimatedDownAmount =
        (effectiveCharge * pkg.minDownPaymentPercent) / 100.0;

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: GestureDetector(
        onTap: () => ctrl.selectPackage(pkg),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: isSelected ? const Color(0xFFEFF4FF) : Colors.white,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF28006D)
                  : const Color(0xFFE2E8F0),
              width: isSelected ? 1.8 : 1,
            ),
            boxShadow: const [
              BoxShadow(
                color: Color(0x08000000),
                blurRadius: 8,
                offset: Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: isSelected
                          ? const Color(0xFF28006D)
                          : const Color(0xFFDCE9FF),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.account_balance_rounded,
                      color: isSelected
                          ? Colors.white
                          : const Color(0xFF28006D),
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          pkg.name,
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 14.5,
                            fontWeight: FontWeight.w700,
                            color: const Color(0xFF0B1C30),
                          ),
                        ),
                        Text(
                          '${pkg.provider} • ${pkg.code}',
                          style: GoogleFonts.plusJakartaSans(
                            fontSize: 11.5,
                            color: const Color(0xFF494552),
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                    decoration: BoxDecoration(
                      color: pkg.apr == 0
                          ? const Color(0xFF56F5F8)
                          : const Color(0xFFDCE9FF),
                      borderRadius: BorderRadius.circular(9999),
                    ),
                    child: Text(
                      '${pkg.apr.toStringAsFixed(pkg.apr == 0 ? 0 : 2)}% APR',
                      style: GoogleFonts.plusJakartaSans(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: const Color(0xFF28006D),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 12,
                runSpacing: 4,
                children: [
                  Text(
                    'Down Payment: ${pkg.minDownPaymentPercent.toStringAsFixed(0)}% (${FinancingFlowController.formatMoney(currency, estimatedDownAmount)})',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF00696B),
                    ),
                  ),
                  Text(
                    'Processing Fee: ${FinancingFlowController.formatMoney(currency, pkg.processingFee)}',
                    style: GoogleFonts.plusJakartaSans(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: const Color(0xFF494552),
                    ),
                  ),
                ],
              ),
              if (isSelected) ...[
                const SizedBox(height: 12),
                Text(
                  'Select Repayment Tenure',
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF28006D),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: pkg.tenureMonths.map((months) {
                    final active = ctrl.selectedTenure == months;
                    return ChoiceChip(
                      label: Text('$months mo'),
                      selected: active,
                      selectedColor: const Color(0xFF28006D),
                      backgroundColor: Colors.white,
                      labelStyle: GoogleFonts.plusJakartaSans(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: active ? Colors.white : const Color(0xFF28006D),
                      ),
                      onSelected: (_) => ctrl.selectTenure(months),
                    );
                  }).toList(),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
