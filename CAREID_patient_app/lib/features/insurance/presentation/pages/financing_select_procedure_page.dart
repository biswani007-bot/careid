import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../../../core/routing/app_routes.dart';
import '../../data/financing_api_service.dart';
import '../state/financing_flow_controller.dart';
import '../widgets/financing_step_widgets.dart';

/// Screen 1 (Step 1 of 4) — Select Procedure.
class FinancingSelectProcedurePage extends StatefulWidget {
  final FinancingFlowController? controller;
  final FinancingCatalogueData? initialCatalogueForTesting;

  const FinancingSelectProcedurePage({
    super.key,
    this.controller,
    this.initialCatalogueForTesting,
  });

  @override
  State<FinancingSelectProcedurePage> createState() =>
      _FinancingSelectProcedurePageState();
}

class _FinancingSelectProcedurePageState
    extends State<FinancingSelectProcedurePage> {
  late final FinancingFlowController _controller;
  late final bool _ownsController;
  final TextEditingController _searchController = TextEditingController();

  String _searchQuery = '';
  String _selectedCategory = 'All';

  @override
  void initState() {
    super.initState();
    if (widget.controller != null) {
      _controller = widget.controller!;
      _ownsController = false;
    } else {
      _controller = FinancingFlowController(
        initialCatalogue: widget.initialCatalogueForTesting,
      );
      _ownsController = true;
    }
    _controller.addListener(_onStateChanged);
    if (_controller.catalogue == null && !_controller.isLoadingCatalogue) {
      _controller.loadCatalogue();
    }
  }

  void _onStateChanged() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _controller.removeListener(_onStateChanged);
    if (_ownsController) {
      _controller.dispose();
    }
    _searchController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final catalogue = _controller.catalogue;
    final selectedProc = _controller.selectedProcedure;

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FF),
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            const FinancingStepAppBar(
              title: 'Select Procedure',
              subtitle: 'Choose a medical procedure to finance',
              currentStep: 1,
            ),
            Expanded(
              child: _buildBody(catalogue),
            ),
          ],
        ),
      ),
      bottomNavigationBar: FinancingStickyBottomCta(
        label: 'Continue to Facility',
        helperText: selectedProc != null
            ? '${selectedProc.name} (${selectedProc.code}) • ${FinancingFlowController.formatMoney(selectedProc.currency, selectedProc.standardCharge)}'
            : null,
        onPressed: selectedProc == null
            ? null
            : () {
                Navigator.of(context).pushNamed(
                  AppRoutes.financingSelectFacility,
                  arguments: _controller,
                );
              },
      ),
    );
  }

  Widget _buildBody(FinancingCatalogueData? catalogue) {
    if (_controller.isLoadingCatalogue && catalogue == null) {
      return const FinancingLoadingSkeleton();
    }
    if (_controller.catalogueError != null && catalogue == null) {
      return FinancingErrorState(
        message: _controller.catalogueError!,
        onRetry: () => _controller.loadCatalogue(force: true),
      );
    }
    if (catalogue == null || catalogue.procedures.isEmpty) {
      return const FinancingEmptyState(
        icon: Icons.medical_information_outlined,
        title: 'No Active Procedures Available',
        subtitle:
            'No active procedures are currently configured in Admin Consultation Management.',
      );
    }

    final categories = <String>{'All'};
    for (final p in catalogue.procedures) {
      if (p.category.trim().isNotEmpty) {
        categories.add(p.category.trim());
      }
    }
    if (!categories.contains(_selectedCategory)) {
      _selectedCategory = 'All';
    }

    final q = _searchQuery.trim().toLowerCase();
    final filtered = catalogue.procedures.where((p) {
      if (_selectedCategory != 'All' &&
          p.category.trim().toLowerCase() != _selectedCategory.toLowerCase()) {
        return false;
      }
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.code.toLowerCase().contains(q) ||
          p.category.toLowerCase().contains(q);
    }).toList();

    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
          child: TextField(
            controller: _searchController,
            onChanged: (v) => setState(() => _searchQuery = v),
            decoration: InputDecoration(
              hintText: 'Search procedure, CPT code, or category...',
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
        SizedBox(
          height: 40,
          child: ListView.separated(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16),
            itemCount: categories.length,
            separatorBuilder: (_, _) => const SizedBox(width: 8),
            itemBuilder: (_, idx) {
              final cat = categories.elementAt(idx);
              final active = _selectedCategory == cat;
              return ChoiceChip(
                label: Text(cat),
                selected: active,
                selectedColor: const Color(0xFF28006D),
                backgroundColor: Colors.white,
                side: BorderSide(
                  color: active
                      ? const Color(0xFF28006D)
                      : const Color(0xFFE2E8F0),
                ),
                labelStyle: GoogleFonts.plusJakartaSans(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: active ? Colors.white : const Color(0xFF494552),
                ),
                onSelected: (_) => setState(() => _selectedCategory = cat),
              );
            },
          ),
        ),
        const SizedBox(height: 10),
        Expanded(
          child: filtered.isEmpty
              ? FinancingEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'No Matching Procedures',
                  subtitle: 'No active procedures match your current filter.',
                )
              : ListView.separated(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 12),
                  itemBuilder: (_, idx) {
                    final proc = filtered[idx];
                    final isSelected =
                        _controller.selectedProcedure?.id == proc.id;
                    return GestureDetector(
                      onTap: () => _controller.selectProcedure(proc),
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
                          crossAxisAlignment: CrossAxisAlignment.start,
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
                                categoryIconFor(proc.category),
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
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 4,
                                    children: [
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFDCE9FF),
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                        ),
                                        child: Text(
                                          proc.code,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w700,
                                            color: const Color(0xFF28006D),
                                          ),
                                        ),
                                      ),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                            horizontal: 8, vertical: 2),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFF00696B)
                                              .withValues(alpha: 0.1),
                                          borderRadius:
                                              BorderRadius.circular(9999),
                                        ),
                                        child: Text(
                                          proc.category,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 10.5,
                                            fontWeight: FontWeight.w600,
                                            color: const Color(0xFF00696B),
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    proc.name,
                                    style: GoogleFonts.plusJakartaSans(
                                      fontSize: 14.5,
                                      fontWeight: FontWeight.w700,
                                      color: const Color(0xFF0B1C30),
                                    ),
                                  ),
                                  if (proc.description.trim().isNotEmpty) ...[
                                    const SizedBox(height: 2),
                                    Text(
                                      proc.description,
                                      maxLines: 2,
                                      overflow: TextOverflow.ellipsis,
                                      style: GoogleFonts.plusJakartaSans(
                                        fontSize: 12,
                                        color: const Color(0xFF494552),
                                      ),
                                    ),
                                  ],
                                  const SizedBox(height: 8),
                                  Row(
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Text(
                                          'Standard: ${FinancingFlowController.formatMoney(proc.currency, proc.standardCharge)}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: GoogleFonts.plusJakartaSans(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w800,
                                            color: const Color(0xFF00696B),
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Icon(
                                        isSelected
                                            ? Icons.check_circle_rounded
                                            : Icons.radio_button_unchecked,
                                        color: isSelected
                                            ? const Color(0xFF28006D)
                                            : const Color(0xFF94A3B8),
                                        size: 20,
                                      ),
                                    ],
                                  ),
                                ],
                              ),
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
