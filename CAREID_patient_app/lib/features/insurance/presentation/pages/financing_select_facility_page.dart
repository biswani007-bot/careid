import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../state/financing_flow_controller.dart';
import '../widgets/financing_step_widgets.dart';

/// Screen 2 (Step 2 of 4) — Select Facility.
class FinancingSelectFacilityPage extends StatefulWidget {
  final FinancingFlowController? controller;

  const FinancingSelectFacilityPage({super.key, this.controller});

  @override
  State<FinancingSelectFacilityPage> createState() =>
      _FinancingSelectFacilityPageState();
}

class _FinancingSelectFacilityPageState
    extends State<FinancingSelectFacilityPage> {
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  FinancingFlowController? _attachedController;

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
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _attachedController?.removeListener(_onStateChanged);
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ctrl = _controller;
    if (ctrl == null ||
        ctrl.catalogue == null ||
        ctrl.selectedProcedure == null) {
      return Scaffold(
        backgroundColor: const Color(0xFFF8F9FF),
        body: SafeArea(
          child: Column(
            children: [
              const FinancingStepAppBar(
                title: 'Select Facility',
                subtitle: 'Choose a hospital or clinic',
                currentStep: 2,
              ),
              const Expanded(
                child: FinancingEmptyState(
                  icon: Icons.local_hospital_outlined,
                  title: 'No Procedure Selected',
                  subtitle: 'Please select a procedure first.',
                ),
              ),
            ],
          ),
        ),
      );
    }

    final proc = ctrl.selectedProcedure!;
    final catalogue = ctrl.catalogue!;
    final selectedFac = ctrl.selectedFacility;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const FinancingStepAppBar(
              title: 'Select Facility',
              subtitle: 'Compare facility chargemaster rates',
              currentStep: 2,
            ),
            Expanded(
              child: catalogue.facilities.isEmpty
                  ? const FinancingEmptyState(
                      icon: Icons.local_hospital_outlined,
                      title: 'No Active Facilities',
                      subtitle:
                          'No active facilities are currently configured in Admin Consultation Management.',
                    )
                  : _buildFacilityList(ctrl, catalogue, proc),
            ),
          ],
        ),
      ),
      bottomNavigationBar: FinancingStickyBottomCta(
        label: 'Continue to Financing',
        helperText: selectedFac != null
            ? '${selectedFac.name} • ${FinancingFlowController.formatMoney(catalogue.effectiveCurrencyFor(proc, selectedFac), catalogue.effectiveChargeFor(proc, selectedFac))}'
            : null,
        onPressed: selectedFac == null
            ? null
            : () {
                ctrl.ensureDefaultPackageSelected();
                Navigator.of(context).pushNamed(
                  AppRoutes.financingSelectPackage,
                  arguments: ctrl,
                );
              },
      ),
    );
  }

  Widget _buildFacilityList(
    FinancingFlowController ctrl,
    dynamic catalogue,
    dynamic proc,
  ) {
    final q = _searchQuery.trim().toLowerCase();
    final filtered = catalogue.facilities.where((fac) {
      if (q.isEmpty) return true;
      return fac.name.toLowerCase().contains(q) ||
          fac.facilityCode.toLowerCase().contains(q) ||
          fac.city.toLowerCase().contains(q) ||
          fac.state.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: const Color(0xFFEFF4FF),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: const Color(0xFF28006D).withValues(alpha: 0.15),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  categoryIconFor(proc.category),
                  size: 20,
                  color: const Color(0xFF28006D),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Selected Procedure (${proc.code})',
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF00696B),
                        ),
                      ),
                      Text(
                        proc.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.plusJakartaSans(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: const Color(0xFF0B1C30),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  FinancingFlowController.formatMoney(
                      proc.currency, proc.standardCharge),
                  style: GoogleFonts.plusJakartaSans(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF28006D),
                  ),
                ),
              ],
            ),
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 10),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search hospital name, code, or city...',
              prefixIcon: const Icon(Icons.search_rounded, size: 20),
              suffixIcon: _searchQuery.isNotEmpty
                  ? IconButton(
                      icon: const Icon(Icons.clear_rounded, size: 18),
                      onPressed: () {
                        _searchController.clear();
                        setState(() => _searchQuery = '');
                      },
                    )
                  : null,
              filled: true,
              fillColor: Colors.white,
              isDense: true,
              contentPadding:
                  const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: const BorderSide(color: Color(0xFFE2E8F0)),
              ),
            ),
          ),
        ),
        Expanded(
          child: filtered.isEmpty
              ? const FinancingEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No Matching Facilities',
                  subtitle: 'No active facilities match your search.',
                )
              : ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 2, 16, 20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, idx) {
                    final fac = filtered[idx];
                    final isSelected = ctrl.selectedFacility?.id == fac.id;
                    final override = catalogue.findOverride(proc.id, fac.id);
                    final effective = catalogue.effectiveChargeFor(proc, fac);
                    final cur = catalogue.effectiveCurrencyFor(proc, fac);

                    return GestureDetector(
                      onTap: () => ctrl.selectFacility(fac),
                      behavior: HitTestBehavior.opaque,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 160),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: isSelected
                              ? const Color(0xFFEFF4FF)
                              : Colors.white,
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
                        child: Row(
                          children: [
                            Container(
                              width: 44,
                              height: 44,
                              decoration: BoxDecoration(
                                color: isSelected
                                    ? const Color(0xFF28006D)
                                    : const Color(0xFFDCE9FF),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                Icons.local_hospital_rounded,
                                color: isSelected
                                    ? Colors.white
                                    : const Color(0xFF28006D),
                                size: 22,
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    fac.name,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0B1C30),
                                    ),
                                  ),
                                  const SizedBox(height: 3),
                                  Text(
                                    '${fac.facilityCode} • ${fac.city}, ${fac.state}',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 11.5,
                                      color: const Color(0xFF494552),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  FinancingFlowController.formatMoney(
                                      cur, effective),
                                  style: GoogleFonts.plusJakartaSans(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w800,
                                    color: const Color(0xFF28006D),
                                  ),
                                ),
                                const SizedBox(height: 3),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 7, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: override != null
                                        ? const Color(0xFF00696B)
                                        : const Color(0xFFE2E8F0),
                                    borderRadius: BorderRadius.circular(9999),
                                  ),
                                  child: Text(
                                    override != null
                                        ? 'Facility Rate'
                                        : 'Standard Rate',
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 9.5,
                                      fontWeight: FontWeight.w700,
                                      color: override != null
                                          ? Colors.white
                                          : const Color(0xFF494552),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }
}
